class_name GridView
extends Node2D
const NightMix = preload("res://core/night_mix.gd")

signal hull_tier_changed(new_tier_id: String, new_tier_name: String, old_tier_id: String, is_upgrade: bool)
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
## 船体内部舱壁底色（#1e2430）：舱内背景与挑高开口共用。
const COLOR_INTERIOR: Color = Color(0.118, 0.141, 0.188, 1.0)
## 舱壁细内框线。
const COLOR_INTERIOR_FRAME: Color = Color(0.204, 0.239, 0.318, 1.0)
## 高架平台：琥珀色踏板条。
const COLOR_PLATFORM: Color = Color(0.88, 0.70, 0.30, 0.92)
## 预览三态：绿 = 合法且够钱，琥珀黄 = 合法但缺废料，红 = 结构非法。
const PREVIEW_STATE_OK: int = 0
const PREVIEW_STATE_NO_SCRAP: int = 1
const PREVIEW_STATE_BAD: int = 2
const PREVIEW_OK: Color = Color(0.25, 0.90, 0.35, 0.18)
const PREVIEW_NO_SCRAP: Color = Color(0.95, 0.72, 0.15, 0.24)
const PREVIEW_BAD: Color = Color(0.95, 0.25, 0.25, 0.18)
const PREVIEW_BORDER_OK: Color = Color(0.35, 0.95, 0.45, 0.85)
const PREVIEW_BORDER_NO_SCRAP: Color = Color(0.98, 0.78, 0.22, 0.90)
const PREVIEW_BORDER_BAD: Color = Color(0.98, 0.32, 0.32, 0.85)
## 建造可达性图形预警：琥珀黄斜纹 + 角落 ! 角标 + 将失去可达性格子的淡橙色虚线边框。
## 红线：封路预警绝不复用 NO_SCRAP 的纯平琥珀底色，也绝不用红叉 / 红色（红色保留给非法放置）。
const PREVIEW_WARN_STRIPE: Color = Color(1.0, 0.76, 0.18, 0.90)
const PREVIEW_WARN_BADGE_BG: Color = Color(0.22, 0.14, 0.02, 0.94)
const PREVIEW_WARN_BADGE_BORDER: Color = Color(1.0, 0.78, 0.22, 0.98)
const PREVIEW_WARN_BADGE_TEXT: Color = Color(1.0, 0.92, 0.60, 1.0)
const PREVIEW_UNREACHABLE_BORDER: Color = Color(1.0, 0.68, 0.34, 0.95)
const PREVIEW_WARN_STRIPE_SPACING: float = 9.0
const PREVIEW_WARN_STRIPE_WIDTH: float = 3.5
const PREVIEW_WARN_BADGE_SIZE: float = 15.0
const PREVIEW_UNREACHABLE_DASH_LEN: float = 7.0
const PREVIEW_UNREACHABLE_GAP_LEN: float = 4.0
const CELL_INSET: int = 1
## 高架平台踏板占格子高度的比例（贴底）。
const PLATFORM_HEIGHT_RATIO: float = 0.28
## 可建位置的高亮色（克制的半透明黄）。
const COLOR_HIGHLIGHT: Color = Color(0.95, 0.85, 0.25, 0.14)
## 结构块短标签的字号与颜色。
const TAG_FONT_SIZE: int = 18
const TAG_COLOR: Color = Color(0.96, 0.97, 1.0, 0.92)

## —— M2 Step 2 水位与断电表现 ——
## 水位三档：< 30% 浅蓝，30% ~ 64% 警示蓝，>= 65% 危险深青蓝。
const COLOR_WATER_LIGHT: Color = Color(0.42, 0.74, 0.96, 0.34)
const COLOR_WATER_WARN: Color = Color(0.20, 0.50, 0.92, 0.46)
const COLOR_WATER_DANGER: Color = Color(0.06, 0.42, 0.74, 0.66)
const COLOR_WATER_SURFACE: Color = Color(0.56, 0.90, 1.0, 0.88)
## 停电警示色调：室内照明变暗并叠加冷蓝。
const COLOR_OUTAGE: Color = Color(0.03, 0.08, 0.24, 0.54)
## 塞钱箱跳闸闪烁警示框（纯空心脉冲亮橙红描边框，不遮挡底层贴图与主角）。
const COLOR_BREAKER_ALERT: Color = Color(1.0, 0.38, 0.14, 0.96)
const COLOR_BREAKER_CORNER: Color = Color(1.0, 0.68, 0.24, 0.98)
const BREAKER_FRAME_BORDER_WIDTH: float = 2.5
const WATER_LABEL_FONT_SIZE: int = 12
const WATER_BADGE_BG: Color = Color(0.06, 0.09, 0.16, 0.72)
const WATER_BADGE_BORDER: Color = Color(0.75, 0.80, 0.88, 0.35)
const WATER_TEXT_COLOR: Color = Color(0.98, 0.96, 0.88, 0.98)
## 水位预警五档（对应 <30% / 30~54% / 55~64% / 65~79% / >=80%）。
const WATER_APPROACH_TRIP_THRESHOLD: float = 55.0
const WATER_TIER1_BG: Color = Color(0.11, 0.10, 0.05, 0.82)
const WATER_TIER1_BORDER: Color = Color(0.96, 0.78, 0.24, 0.82)
const WATER_TIER1_TEXT: Color = Color(1.0, 0.88, 0.38, 1.0)
const WATER_TIER2_BG: Color = Color(0.16, 0.09, 0.04, 0.86)
const WATER_TIER2_BORDER: Color = Color(1.0, 0.56, 0.16, 0.92)
const WATER_TIER2_TEXT: Color = Color(1.0, 0.68, 0.24, 1.0)
const WATER_TIER3_BG: Color = Color(0.38, 0.06, 0.07, 0.90)
const WATER_TIER3_BORDER: Color = Color(0.98, 0.30, 0.26, 0.92)
const WATER_TIER3_TEXT: Color = Color(1.0, 0.90, 0.86, 1.0)
const WATER_TIER4_BG: Color = Color(0.56, 0.05, 0.07, 0.95)
const WATER_TIER4_BORDER: Color = Color(1.0, 0.45, 0.36, 0.95)
const WATER_TIER4_BORDER_BRIGHT: Color = Color(1.0, 0.86, 0.66, 1.0)
const WATER_TIER4_TEXT: Color = Color(1.0, 0.96, 0.92, 1.0)
const WATER_TREND_UP_COLOR: Color = Color(1.0, 0.36, 0.22, 1.0)
const WATER_TREND_DOWN_COLOR: Color = Color(0.28, 0.96, 0.78, 1.0)
const BREAKER_BAR_HEIGHT: float = 8.0
const BREAKER_FLASH_SPEED: float = 8.0
## 水电表现层级顺序：氛围暖光(15) < 停电遮罩(16) < 积水层(17) < 应急引导光(18) < 玩家(20) < 反馈特效(21) < 破洞(30) < 水位标签(32) < 危机脉冲框(33) < 塞钱箱警示/合闸条(35) < [E] 意图提示(40)。
const ATMOSPHERE_LAYER_Z: int = Z_LAYER.ATMOSPHERE
const OUTAGE_LAYER_Z: int = Z_LAYER.OUTAGE
const WATER_LAYER_Z: int = Z_LAYER.COMPARTMENT_WATER
const EMERGENCY_GLOW_LAYER_Z: int = Z_LAYER.OUTAGE
const FEEDBACK_LAYER_Z: int = Z_LAYER.FEEDBACK
const WATER_LABEL_LAYER_Z: int = Z_LAYER.WATER_LABEL
const HAZARD_FOCUS_LAYER_Z: int = Z_LAYER.FOCUS
const BREAKER_LAYER_Z: int = Z_LAYER.BREAKER
const INTERACT_PROMPT_LAYER_Z: int = Z_LAYER.PROMPT
## 昼夜/停电三态背景调制与氛围光影色值。
const ART_DAY_BACKDROP_MODULATE: Color = Color(1.0, 1.0, 1.0, 1.0)
const ART_NIGHT_BACKDROP_MODULATE: Color = Color(0.64, 0.70, 0.88, 1.0)
const ART_TRIPPED_BACKDROP_MODULATE: Color = Color(0.46, 0.52, 0.74, 1.0)
const ART_NIGHT_CABIN_GLOW_OUTER: Color = Color(1.0, 0.76, 0.38, 0.08)
const ART_NIGHT_LANTERN_OUTER: Color = Color(1.0, 0.78, 0.36, 0.14)
const ART_NIGHT_LANTERN_INNER: Color = Color(1.0, 0.88, 0.55, 0.18)
const ART_TRIPPED_PLAYER_GLOW_OUTER: Color = Color(0.95, 0.88, 0.68, 0.14)
const ART_TRIPPED_PLAYER_GLOW_INNER: Color = Color(1.0, 0.94, 0.78, 0.18)
const ART_TRIPPED_BREAKER_GLOW: Color = Color(1.0, 0.44, 0.24, 0.18)
const ART_POWER_FLASH_COLOR: Color = Color(1.0, 0.88, 0.52, 0.34)
const POWER_RECOVERY_FLASH_SEC: float = 0.30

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
const ART_BACKDROP_Z: int = Z_LAYER.SEA_BACK
## 高架平台（覆盖层）专用贴图键。
static var art_config := ConfigLoader.load_dict(ART_MANIFEST_PATH)
static var slots: Dictionary = art_config.structure
static var ART_PLATFORM_KEY: String = slots.platform
static var ART_LADDER_TOP_KEY: String = slots.ladder_top
static var ART_LADDER_MID_KEY: String = slots.ladder_mid
static var ART_LADDER_BOTTOM_KEY: String = slots.ladder_bottom
static var ART_DECK_FLOOR_KEY: String = slots.wall
static var ART_WINDOW_KEY: String = slots.window
static var ART_BROKEN_WINDOW_KEY: String = slots.broken_window
static var ART_LEAK_HOLE_KEY: String = slots.leak
static var ART_PLAYER_IDLE: String = art_config.fallback_poses.idle
static var ART_PLAYER_HAMMER: String = art_config.fallback_poses.hammer
static var ART_PLAYER_PANIC: String = art_config.fallback_poses.panic
static var ART_PLAYER_BAIL: String = art_config.fallback_poses.bail
static var ART_PLAYER_RUN: String = art_config.fallback_poses.run
static var state_art := BlockCatalog.state_art()
static var ART_PUMP_ON_KEY: String = state_art.get(FloodSystem.PUMP_BLOCK_ID, {}).get("on", "")
static var ART_PUMP_OFF_KEY: String = state_art.get(FloodSystem.PUMP_BLOCK_ID, {}).get("off", "")
const ART_CABIN_WALL_Z := Z_LAYER.CABIN_WALL
const ART_LEAK_HOLE_Z := Z_LAYER.LEAK_DECAL
const VIEWPORT_BOTTOM_MARGIN := 24.0
var edges: CabinEdgesView
var hull_tiers: HullTierSystem = HullTierSystem.new()
var _current_hull_tier_id: String = ""
var _current_hull_tier_index: int = 0
var _current_hull_tier_name: String = ""
var _default_hull_art_entries: Dictionary = {}
var _tier_beam_texture: Texture2D = null
var _hull_tier_listeners: Array[Node] = []

const ART_DEBUG_KEYS: Array[int] = [
	KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6,
	KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
]
## 立绘切姿势的宽限时间（毫秒）：按住 E 的那几帧要立刻切到挥槌姿势。
const ART_POSE_GRACE_MS: int = 200
## —— Step 2b-2 / 2b-3 通行结构视觉辨识强化与明度分级（纯程序化叠加，沿用和风暖木深棕/炭墨色调）——
const ART_SEAM_SOFTENER_Z: int = Z_LAYER.SEAM
const ART_FLOOR_BEAM_Z: int = Z_LAYER.STRUCTURE_BACK
const ART_PLATFORM_BEAM_Z: int = Z_LAYER.STRUCTURE_BACK
const ART_WALL_PILLAR_Z: int = Z_LAYER.HULL_FORE
const ART_WALL_PILLAR_WIDTH: float = 7.0
const ART_FLOOR_BEAM_HEIGHT: float = 5.0
const ART_BEAM_FILL_COLOR: Color = Color(0.231, 0.149, 0.086, 0.96)
const ART_BEAM_HIGHLIGHT_COLOR: Color = Color(0.74, 0.57, 0.36, 0.92)
const ART_BEAM_SHADOW_TOP_COLOR: Color = Color(0.06, 0.04, 0.02, 0.50)
const ART_BEAM_SHADOW_BOTTOM_COLOR: Color = Color(0.06, 0.04, 0.02, 0.22)
const ART_PLATFORM_BEAM_FILL: Color = Color(0.231, 0.149, 0.086, 0.95)
const ART_PLATFORM_BEAM_HIGHLIGHT: Color = Color(0.78, 0.60, 0.36, 0.94)
const ART_SEAM_VEIL_COLOR: Color = Color(0.55, 0.42, 0.29, 0.64)
const ART_PILLAR_INK_COLOR: Color = Color(0.09, 0.06, 0.04, 0.92)
const ART_PILLAR_WOOD_COLOR: Color = Color(0.21, 0.13, 0.08, 0.96)
const ART_PILLAR_HIGHLIGHT_COLOR: Color = Color(0.46, 0.33, 0.21, 0.85)
const ART_LADDER_FLAT_TOP_TRIM_PX: float = 6.0
const ART_WINDOW_SCALE_T1: float = 0.75
const ART_WINDOW_SCALE_T3: float = 0.66
const ART_WINDOW_BACK_Z: int = Z_LAYER.CABIN_WALL - 1

var _grid: GridModel = null
## M2 甲板算算法（可选）：按列独立判定船体内部。未接入时退回行包络判定，M1 行为不变。
var _ops: M2DeckOps = null
var _cell_layer: Node2D = null
var _frame_layer: Node2D = null
var _whitebox_ladder_layer: Node2D = null
var _platform_layer: Node2D = null
var _label_layer: Node2D = null
var _block_layer: Node2D = null
var _highlight_layer: Node2D = null
var _highlight_rects: Array[ColorRect] = []
var _preview: ColorRect = null
var _preview_border: ReferenceRect = null
var _preview_mask_layer: Node2D = null
var _preview_mask_cells: Array[Vector2i] = []
var _preview_ghost: TextureRect = null
var _preview_ghost_card: BlockDefinition = null
var _preview_ghost_cell: Vector2i = Vector2i(-1, -1)
var _preview_state: int = PREVIEW_STATE_OK
## 建造预览的可达性图形预警状态（纯表现层，不改任何放置规则）。
var _preview_warn_layer: Node2D = null
var _preview_access_warning: bool = false
var _preview_blocking_cells: Array[Vector2i] = []
var _preview_unreachable_cells: Array[Vector2i] = []
var _preview_warn_rect: Rect2 = Rect2()
var _cell_bounds := Rect2i()
var _cell_positions: Array[Vector2i] = []
var _cell_rects: Array[ColorRect] = []
var _cell_frames: Array[ColorRect] = []
var _cell_labels: Array[Label] = []
var _platform_rects: Dictionary = {}
var _visuals: Dictionary = {}

## —— M2 Step 2 水电表现（视图零状态：只读 FloodSystem）——
var _flood: FloodSystem = null
var _water_layer: Node2D = null
var _water_label_layer: Node2D = null
var _outage_layer: Node2D = null
var _outage_rect: ColorRect = null
var _breaker_layer: Node2D = null
var _breaker_frames: Array[ColorRect] = []
var _breaker_bar_bg: ColorRect = null
var _breaker_bar_fill: ColorRect = null
var _breaker_buffer_label: Label = null
var _interact_prompt_layer: Node2D = null
var _interact_prompt_label: Label = null
var _pump_impairment_layer: Node2D = null
var _pump_impairment_badges: Dictionary = {}
## N2 昼夜/停电三态氛围光影、涉水/舀水/水泵即时反馈与活跃危机脉冲框。
var _current_phase: int = GameCycle.Phase.DAY
var _phase_synced: bool = false
var _atmosphere_layer: Node2D = null
var _emergency_glow_layer: Node2D = null
var _feedback_layer: Node2D = null
var _hazard_focus_layer: Node2D = null
var _wading_badge: Label = null
var _bail_rate_badge: Label = null
var _power_flash_timer: float = 0.0
var _wading_active: bool = false
var _bailing_active: bool = false
var _working_pump_ids: Dictionary = {}
var _redundant_pump_badges: Dictionary = {}
var _active_hazard_focus_entries: Array[Dictionary] = []
## 分舱 id -> 水体矩形 / 水面高光线 / 主水位百分比标签 / 主涨跌趋势标签。
var _water_rects: Dictionary = {}
var _water_surface_lines: Dictionary = {}
var _water_labels: Dictionary = {}
var _water_trend_labels: Dictionary = {}
## 水盆 id -> 水位百分比标签 / 涨跌趋势标签；分舱 id -> 当前水盆 id 列表。
## 4.5A 起仅作兼容查询索引：唯一权威容器是 _badge_rows，绝不独立创建/持有/销毁第二套标签。
var _water_basin_labels: Dictionary = {}
var _water_basin_trends: Dictionary = {}
var _comp_basin_keys: Dictionary = {}
## —— 4.5A 唯一百分比角标总线（只负责室内 [百分比] 与 [过载缓冲]）——
## key -> 角标行记录 {key, generation, compartment_id, anchor_cell, main_label, trend_label,
## buffer_label, main_rect, buffer_rect, wet, level, wet_cells, cells,
## floor_indices, buffer_seconds}。
var _badge_rows: Dictionary = {}
var _badge_generation: int = 0
## 视野签名：相机平移/缩放/窗口改变时重新计算角标锚点。
var _last_badge_view_key: String = ""
var _power_tripped: bool = false
var _flash_time: float = 0.0

## —— M3 美术层状态（视图零状态：只读清单与外部指令）——
## 贴图键 -> {texture, scale, anchor, span, z_index}
var _art_entries: Dictionary = {}
var _art_layer: Node2D = null
## 格子 -> Sprite2D / 平台 -> Sprite2D / occupant_id -> Sprite2D
var _art_cell_sprites: Dictionary = {}
var _art_cabin_sprites: Dictionary = {}
var _art_ladder_sprites: Dictionary = {}
var _art_platform_sprites: Dictionary = {}
var _art_block_sprites: Dictionary = {}
var _art_player_sprite: Sprite2D = null
## F3 强制白盒调试视图。
var _art_whitebox: bool = false
## 夜间分层融色：当前是否处于常规通电夜启用态 + 场景注入的挂画覆盖层引用。
var _night_mix_active: bool = false
var _night_mix_suppressed: bool = false
var _artwork_overlay_ref: Node = null
## 背景结构附加节点（船体木壳 ShipHullOrnament / 外廊栏杆 ExteriorDeckView）：统一 0.15 档。
var _night_mix_structure_extras: Array[CanvasItem] = []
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
## 梯子垂直投影表：格子 -> {"key": String, "flat_top": bool}
var _art_ladder_layout: Dictionary = {}
var _art_ladder_runs: Array = []
var _art_ladder_flat_top_cells: Array[Vector2i] = []
## 破洞漏水的叠加贴图：格子 -> Sprite2D。
var _art_leak_sprites: Dictionary = {}
## 正在被撞窗危机威胁的外缘舷窗：格子 -> true。
var _art_broken_windows: Dictionary = {}
## 场景里的危机系统（表现层只读它的活跃危机列表）。
var _art_hazard_manager: HazardManager = null
var _crew_layer: Node2D = null
## Step 2b-2 通行结构视觉强化层（仅美术模式显示，F3 切回白盒立即隐藏）。
var _art_seam_layer: Node2D = null
var _art_beam_layer: Node2D = null
var _art_platform_beam_layer: Node2D = null
var _art_pillar_layer: Node2D = null
var _art_window_back_layer: Node2D = null
var _art_window_back_entries: Array[Dictionary] = []
var _art_window_back_cells: Dictionary = {}
var _art_seam_rects: Array[Rect2] = []
var _art_seam_cells: Dictionary = {}
var _art_floor_beam_entries: Array[Dictionary] = []
var _art_floor_beam_cells: Dictionary = {}
var _art_platform_beam_entries: Array[Rect2] = []
var _art_platform_beam_cells: Dictionary = {}
var _art_wall_pillar_entries: Array[Dictionary] = []
var _art_wall_pillar_cells: Dictionary = {}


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
	_backup_default_hull_art_entries()
	_apply_hull_tier_internal(false, true)
	_setup_backdrop()
	_setup_readability_layers()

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
	_highlight_layer.z_index = Z_LAYER.UI_PREVIEW
	add_child(_highlight_layer)

	_outage_layer = Node2D.new()
	_outage_layer.name = "OutageLayer"
	_outage_layer.z_index = OUTAGE_LAYER_Z
	add_child(_outage_layer)

	_atmosphere_layer = Node2D.new()
	_atmosphere_layer.name = "AtmosphereLayer"
	_atmosphere_layer.z_index = ATMOSPHERE_LAYER_Z
	_atmosphere_layer.visible = false
	_atmosphere_layer.draw.connect(_on_draw_atmosphere_layer)
	add_child(_atmosphere_layer)

	_water_layer = Node2D.new()
	_water_layer.name = "WaterLayer"
	_water_layer.z_index = WATER_LAYER_Z
	add_child(_water_layer)

	_emergency_glow_layer = Node2D.new()
	_emergency_glow_layer.name = "EmergencyGlowLayer"
	_emergency_glow_layer.z_index = EMERGENCY_GLOW_LAYER_Z
	_emergency_glow_layer.visible = false
	_emergency_glow_layer.draw.connect(_on_draw_emergency_glow_layer)
	add_child(_emergency_glow_layer)

	_feedback_layer = Node2D.new()
	_feedback_layer.name = "FeedbackLayer"
	_feedback_layer.z_index = FEEDBACK_LAYER_Z
	_feedback_layer.draw.connect(_on_draw_feedback_layer)
	add_child(_feedback_layer)

	_water_label_layer = Node2D.new()
	_water_label_layer.name = "WaterLabelLayer"
	_water_label_layer.z_index = WATER_LABEL_LAYER_Z
	add_child(_water_label_layer)

	_hazard_focus_layer = Node2D.new()
	_hazard_focus_layer.name = "HazardFocusLayer"
	_hazard_focus_layer.z_index = HAZARD_FOCUS_LAYER_Z
	_hazard_focus_layer.draw.connect(_on_draw_hazard_focus_layer)
	add_child(_hazard_focus_layer)

	_breaker_layer = Node2D.new()
	_breaker_layer.name = "BreakerLayer"
	_breaker_layer.z_index = BREAKER_LAYER_Z
	add_child(_breaker_layer)

	_interact_prompt_layer = Node2D.new()
	_interact_prompt_layer.name = "InteractPromptLayer"
	_interact_prompt_layer.z_index = INTERACT_PROMPT_LAYER_Z
	add_child(_interact_prompt_layer)
	_build_interact_prompt()
	_build_feedback_badges()
	_build_breaker_buffer_label()

	_build_cells()
	_build_preview()
	_build_outage_overlay()
	refresh_cells()

	# 视图单向订阅水电信号：自己不改任何数据，只做刷新。
	EventBus.flood_updated.connect(_on_flood_updated)
	EventBus.compartment_topology_changed.connect(_on_topology_changed)
	EventBus.breaker_tripped.connect(_on_breaker_tripped)
	EventBus.breaker_reset.connect(_on_breaker_reset)
	EventBus.overload_buffer_updated.connect(_on_overload_buffer_updated)
	# 危机信号：破洞漏水的叠加贴图 + 外缘舷窗的破损态 + 昼夜切换清场同步。
	EventBus.hazard_spawned.connect(_on_hazard_spawned)
	EventBus.hazard_resolved.connect(_on_hazard_resolved)
	EventBus.phase_changed.connect(_on_phase_changed)


## 接入 M2 甲板算算法：视图据此按列独立判定船体内部。
func bind_deck_ops(ops: M2DeckOps) -> void:
	_ops = ops
	if edges == null:
		edges = CabinEdgesView.new()
		add_child(edges)
		edges.setup(_grid, slots, _art_entries)
		if not _current_hull_tier_id.is_empty() and edges.has_method("apply_hull_tier"):
			edges.apply_hull_tier(_current_hull_tier_id, hull_tiers)


## 显式绑定玩家节点（可选；未调用时从同父节点自动查找）。
func bind_player(player: Player) -> void:
	_art_player_ref = player
	if player != null:
		_art_player_body = player.get("_rect") as CanvasItem
		_art_player_tag = player.get("_label") as CanvasItem
		if not player.repair_held.is_connected(_on_player_repair_held):
			player.repair_held.connect(_on_player_repair_held)


## 显式绑定危机管理器（可选；未调用时从同父节点自动查找）。
func bind_hazard_manager(hazards: HazardManager) -> void:
	_art_hazard_manager = hazards


## 显式绑定船员层（用于 F3 白盒切换时同步 CompanionActor 外观）。
func bind_crew_layer(layer: Node2D) -> void:
	_crew_layer = layer
	_sync_crew_whitebox()


func _sync_crew_whitebox() -> void:
	if _crew_layer == null or not is_instance_valid(_crew_layer):
		return
	for child: Node in _crew_layer.get_children():
		if child is CompanionActor:
			(child as CompanionActor).set_whitebox_mode(_art_whitebox)


## 按当前格子类型与占格情况刷新底色、舱壁分层与短标签。
func refresh_cells() -> void:
	if _grid == null:
		return
	_apply_hull_tier_internal(true, false)
	# 旧船可能比当前配置多一层，按恢复后的真实网格更新绘制范围。
	if _cell_bounds != _grid.get_full_bounds():
		for child in _cell_layer.get_children():
			child.queue_free()
		_cell_frames.clear()
		_cell_positions.clear()
		_cell_rects.clear()
		for label in _cell_labels:
			label.queue_free()
		_cell_labels.clear()
		for sprites in [_art_cell_sprites, _art_cabin_sprites]:
			for sprite in sprites.values():
				sprite.queue_free()
			sprites.clear()
		_build_cells()
	if edges != null:
		edges.refresh(not _art_whitebox)
	var hull_ranges: Dictionary = _compute_row_hull_ranges()
	# 每列地板的最上行 / 最下行：船底龙骨与顶层封边要用。
	_art_column_bounds = _compute_column_floor_bounds()
	# 梯子跨格向下投影表：先于格子渲染计算，供 _cell_art_key 与跨格梯段叠加共用。
	_art_ladder_layout = _compute_ladder_visual_layout()
	_art_ladder_flat_top_cells.clear()
	for layout_cell: Variant in _art_ladder_layout.keys():
		var info: Dictionary = _art_ladder_layout[layout_cell]
		if bool(info.get("flat_top", false)):
			_art_ladder_flat_top_cells.append(layout_cell as Vector2i)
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
			_:
				color = COLOR_INTERIOR if interior else COLOR_VOID
		if _has_inset_window(cell):
			color = COLOR_WINDOW
		elif cell_type == GridModel.CellType.FLOOR and _grid.is_occupied(cell):
			color = COLOR_FLOOR_OCCUPIED
		rect.color = color
		# 舱内背景套一圈细内框线；挑高开口不再套独立浅色内框，
		# 打通楼板后底色与船舱内部背景自然融为一体。
		frame.visible = interior
		var tag: String = _cell_tag(cell)
		label.text = tag
		label.visible = tag != ""
		# 美术：有贴图就画 Sprite2D 并隐藏白盒色块与短标签；没贴图保持白盒。
		_refresh_cell_art(cell, index, interior)
	_refresh_projected_ladder_art()
	if _frame_layer != null and is_instance_valid(_frame_layer):
		_frame_layer.visible = _art_whitebox
	if _whitebox_ladder_layer != null and is_instance_valid(_whitebox_ladder_layer):
		_whitebox_ladder_layer.visible = _art_whitebox
		if _art_whitebox:
			_whitebox_ladder_layer.queue_redraw()
	_refresh_platforms()
	_refresh_platform_art()
	# 平台贴图启用时同步藏掉 "台" 字短标签。
	_refresh_platform_labels()
	_refresh_readability_overlays()
	if _flood != null:
		refresh_water()
	if _art_background_rect != null:
		_art_background_rect.visible = not _backdrop_active()


## 这一格的结构短标签（没有标签的结构格返回空串）。平台标签优先。
func _cell_tag(cell: Vector2i) -> String:
	if _grid.is_platform(cell):
		return "台"
	if _has_inset_window(cell):
		return "窗"
	match _grid.get_cell_type(cell):
		GridModel.CellType.WINDOW:
			return "窗"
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
	return cell_type in [GridModel.CellType.FLOOR, GridModel.CellType.LADDER]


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
			float(cell.y + 1) * cell_size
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
	visual.apply_visual_tier(hull_tiers.get_active_visual_tier_id())
	_sync_mount_visual(visual, occupant, definition)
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
	if _redundant_pump_badges.has(occupant_id):
		var badge: Label = _redundant_pump_badges[occupant_id] as Label
		_redundant_pump_badges.erase(occupant_id)
		if is_instance_valid(badge):
			badge.queue_free()
	if is_instance_valid(visual):
		visual.queue_free()
	return true


## 显示半透明预览框：绿 = 合法且够钱，琥珀黄 = 合法但缺废料，红 = 结构非法。
## state 取值见 PREVIEW_STATE_*。
## access_warning / blocking_cells / unreachable_cells 由 BuildController 单次可达性计算透传：
## - 可放但会封路（OK + warning）：保留合法底色，叠加琥珀黄斜纹 + 角落 ! 角标；
## - 缺废料且会封路（NO_SCRAP + warning）：保持 NO_SCRAP 主底色不变，只附加受影响格淡橙虚线轮廓，绝不误导为可放；
## - unreachable_cells：在对应船舱格画淡橙色虚线边框；为空但 warning 为真时至少标注阻断预览占格。
## 本函数只负责绘制，绝不更改放置判定。
func set_preview(
	cell: Vector2i,
	size: Vector2i,
	state: int,
	access_warning: bool = false,
	blocking_cells: Array = [],
	unreachable_cells: Array = [],
	footprint_cells: Array = []
) -> void:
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
	if _ops != null and _ops.has_floor_below(cell + Vector2i(0, size.y - 1)):
		_preview.size.y -= CabinEdgesView.FLOOR_SURFACE_INSET
	_preview_state = state
	var border_color: Color = PREVIEW_BORDER_BAD
	match state:
		PREVIEW_STATE_OK:
			_preview.color = PREVIEW_OK
			border_color = PREVIEW_BORDER_OK
		PREVIEW_STATE_NO_SCRAP:
			_preview.color = PREVIEW_NO_SCRAP
			border_color = PREVIEW_BORDER_NO_SCRAP
		_:
			_preview.color = PREVIEW_BAD
			border_color = PREVIEW_BORDER_BAD
	if _preview_border != null:
		_preview_border.visible = footprint_cells.is_empty()
		_preview_border.size = _preview.size
		_preview_border.border_color = border_color
	if _preview_ghost != null:
		_preview_ghost.size = _preview.size
	_preview.visible = true
	_preview_mask_cells = _to_cell_array(footprint_cells)
	_preview.self_modulate.a = 1.0 if _preview_mask_cells.is_empty() else 0.0
	_preview_mask_layer.visible = not _preview_mask_cells.is_empty()
	_preview_mask_layer.queue_redraw()
	_preview_warn_rect = Rect2(_preview.position, _preview.size)
	_preview_access_warning = access_warning and state != PREVIEW_STATE_BAD
	_preview_blocking_cells = _to_cell_array(blocking_cells)
	_preview_unreachable_cells = _to_cell_array(unreachable_cells)
	if _preview_warn_layer != null and is_instance_valid(_preview_warn_layer):
		_preview_warn_layer.visible = _preview_access_warning
		_preview_warn_layer.queue_redraw()


func _to_cell_array(raw: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for item: Variant in raw:
		if item is Vector2i:
			cells.append(item as Vector2i)
	return cells


func get_preview_footprint_cells() -> Array[Vector2i]:
	return _preview_mask_cells.duplicate()


func _draw_preview_mask() -> void:
	for cell: Vector2i in _preview_mask_cells:
		var rect := Rect2(Vector2(cell) * _grid.cell_size - _preview.position, Vector2.ONE * _grid.cell_size)
		rect = rect.intersection(Rect2(Vector2.ZERO, _preview.size))
		_preview_mask_layer.draw_rect(rect, _preview.color)
		_preview_mask_layer.draw_rect(rect.grow(-1.0), _preview_border.border_color, false, 2.0)


## 当前预览的封路图形预警模式（自检用）：none / blocking / no_scrap_blocking。
func get_preview_warning_mode() -> String:
	if not _preview_access_warning:
		return "none"
	if _preview_state == PREVIEW_STATE_NO_SCRAP:
		return "no_scrap_blocking"
	if _preview_state == PREVIEW_STATE_OK:
		return "blocking"
	return "none"


func is_preview_access_warning_active() -> bool:
	return _preview_access_warning


func has_preview_warning_stripes() -> bool:
	return _preview_access_warning and _preview_state == PREVIEW_STATE_OK


func has_preview_warning_badge() -> bool:
	return _preview_access_warning and _preview_state == PREVIEW_STATE_OK


func get_preview_blocking_cells() -> Array[Vector2i]:
	return _preview_blocking_cells.duplicate()


func get_preview_unreachable_cells() -> Array[Vector2i]:
	return _preview_unreachable_cells.duplicate()


## 预览封路预警层绘制：斜纹 + ! 角标 + 受影响格淡橙色虚线轮廓（全部在 GridView 局部坐标）。
func _on_draw_preview_access_warning() -> void:
	if _preview_warn_layer == null or not _preview_access_warning or _grid == null:
		return
	if _preview_warn_rect.size.x <= 0.0 or _preview_warn_rect.size.y <= 0.0:
		return
	var cell_size: float = float(_grid.cell_size)
	# 1) 可放但会封路：合法底色上叠加琥珀黄斜纹 + 右上角 ! 角标（红色/红叉仅保留给非法放置）。
	if _preview_state == PREVIEW_STATE_OK:
		if _preview_mask_cells.is_empty():
			_draw_preview_hatch(_preview_warn_layer, _preview_warn_rect, PREVIEW_WARN_STRIPE, PREVIEW_WARN_STRIPE_SPACING, PREVIEW_WARN_STRIPE_WIDTH)
			_draw_preview_warn_badge(_preview_warn_layer, _preview_warn_rect)
		else:
			for cell: Vector2i in _preview_mask_cells:
				var rect := Rect2(Vector2(cell) * cell_size, Vector2.ONE * cell_size).intersection(_preview_warn_rect)
				_draw_preview_hatch(_preview_warn_layer, rect, PREVIEW_WARN_STRIPE, PREVIEW_WARN_STRIPE_SPACING, PREVIEW_WARN_STRIPE_WIDTH)
			_draw_preview_warn_badge(_preview_warn_layer, Rect2(Vector2(_preview_mask_cells[0]) * cell_size, Vector2.ONE * cell_size))
	# 2) 将失去可达性的格子：淡橙色虚线边框；列表为空但 warning 为真时标注关键阻断占格。
	var affected: Array[Vector2i] = _preview_unreachable_cells
	if affected.is_empty():
		affected = _preview_blocking_cells
	for cell: Vector2i in affected:
		var rect: Rect2 = Rect2(
			Vector2(float(cell.x) * cell_size, float(cell.y) * cell_size),
			Vector2(cell_size, cell_size)
		).grow(-2.0)
		_draw_dashed_rect(_preview_warn_layer, rect, PREVIEW_UNREACHABLE_BORDER, 2.0, PREVIEW_UNREACHABLE_DASH_LEN, PREVIEW_UNREACHABLE_GAP_LEN)


## 在 rect 内绘制 45° 斜向条纹（线段经矩形裁剪，不溢出预览占格）。
func _draw_preview_hatch(layer: Node2D, rect: Rect2, color: Color, spacing: float, line_width: float) -> void:
	if spacing <= 0.5:
		return
	var offset: float = -rect.size.y
	while offset < rect.size.x:
		var a: Vector2 = Vector2(rect.position.x + offset, rect.end.y)
		var b: Vector2 = Vector2(rect.position.x + offset + rect.size.y, rect.position.y)
		var clipped: Array = _clip_segment_to_rect(a, b, rect)
		if clipped.size() == 2:
			layer.draw_line(clipped[0] as Vector2, clipped[1] as Vector2, color, line_width, true)
		offset += spacing


## Liang-Barsky 线段-矩形裁剪：返回 [起点, 终点]，完全在外返回空数组。
func _clip_segment_to_rect(a: Vector2, b: Vector2, rect: Rect2) -> Array:
	var d: Vector2 = b - a
	var t0: float = 0.0
	var t1: float = 1.0
	var p: Array[float] = [-d.x, d.x, -d.y, d.y]
	var q: Array[float] = [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y]
	for i: int in range(4):
		if absf(p[i]) < 0.00001:
			if q[i] < 0.0:
				return []
			continue
		var t: float = q[i] / p[i]
		if p[i] < 0.0:
			t0 = maxf(t0, t)
		else:
			t1 = minf(t1, t)
		if t0 > t1:
			return []
	return [a + d * t0, a + d * t1]


func _draw_preview_warn_badge(layer: Node2D, rect: Rect2) -> void:
	var badge: float = PREVIEW_WARN_BADGE_SIZE
	var pos: Vector2 = Vector2(rect.end.x - badge - 2.0, rect.position.y + 2.0)
	var badge_rect: Rect2 = Rect2(pos, Vector2(badge, badge))
	layer.draw_rect(badge_rect, PREVIEW_WARN_BADGE_BG, true)
	layer.draw_rect(badge_rect, PREVIEW_WARN_BADGE_BORDER, false, 1.5)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		layer.draw_string(font, Vector2(pos.x, pos.y + badge - 3.0), "!", HORIZONTAL_ALIGNMENT_CENTER, badge, 12, PREVIEW_WARN_BADGE_TEXT)


func _draw_dashed_rect(layer: Node2D, rect: Rect2, color: Color, width: float, dash_len: float, gap_len: float) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	_draw_dashed_line(layer, rect.position, Vector2(rect.end.x, rect.position.y), color, width, dash_len, gap_len)
	_draw_dashed_line(layer, Vector2(rect.end.x, rect.position.y), rect.end, color, width, dash_len, gap_len)
	_draw_dashed_line(layer, rect.end, Vector2(rect.position.x, rect.end.y), color, width, dash_len, gap_len)
	_draw_dashed_line(layer, Vector2(rect.position.x, rect.end.y), rect.position, color, width, dash_len, gap_len)


func _draw_dashed_line(layer: Node2D, from: Vector2, to: Vector2, color: Color, width: float, dash_len: float, gap_len: float) -> void:
	var total: float = from.distance_to(to)
	if total <= 0.001:
		return
	var dir: Vector2 = (to - from) / total
	var step: float = maxf(dash_len + gap_len, 0.5)
	var cursor: float = 0.0
	while cursor < total:
		var seg_end: float = minf(cursor + dash_len, total)
		layer.draw_line(from + dir * cursor, from + dir * seg_end, color, width, true)
		cursor += step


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
	_preview_mask_cells.clear()
	if _preview_mask_layer != null:
		_preview_mask_layer.visible = false
	if _preview_ghost != null:
		_preview_ghost.visible = false
		_preview_ghost.texture = null
	_preview_ghost_card = null
	_preview_ghost_cell = Vector2i(-1, -1)
	_preview_access_warning = false
	_preview_blocking_cells.clear()
	_preview_unreachable_cells.clear()
	if _preview_warn_layer != null and is_instance_valid(_preview_warn_layer):
		_preview_warn_layer.visible = false


## 解析建造/搬移预览幽灵图贴图（按当前船体展示世代自动换肤）。
func resolve_block_preview_texture(card: BlockDefinition) -> Texture2D:
	if card == null:
		return null
	var active_tier_id: String = hull_tiers.get_active_visual_tier_id() if hull_tiers != null else ""
	var tier_path: String = card.resolve_tier_texture_path(active_tier_id)
	if not tier_path.is_empty() and ResourceLoader.exists(tier_path, "Texture2D"):
		var tier_tex: Texture2D = ResourceLoader.load(tier_path, "Texture2D") as Texture2D
		if tier_tex != null:
			return tier_tex
	if not card.art_key.is_empty():
		var general_path: String = str(preload("res://entities/blocks/furniture_ornament.gd").slots.get(card.art_key, ""))
		if not general_path.is_empty() and ResourceLoader.exists(general_path, "Texture2D"):
			var gtex: Texture2D = ResourceLoader.load(general_path, "Texture2D") as Texture2D
			if gtex != null:
				return gtex
		var lib_tex: Texture2D = BlockVisual._get_art_library().get_texture(card.art_key)
		if lib_tex != null:
			return lib_tex
	var states: Dictionary = state_art.get(card.id, {}) as Dictionary
	var on_key: String = str(states.get("on", ""))
	if not on_key.is_empty() and _art_entries.has(on_key):
		return (_art_entries[on_key] as Dictionary).get("texture", null) as Texture2D
	return null


## 按纯数据字段计算挑台/最外临海设施的外海朝向翻转态（左侧朝左、右侧朝右，绝不向内戳进船舱）。
func compute_outward_flip_h(base_cell: Vector2i, card: BlockDefinition) -> bool:
	if _ops == null or card == null or not card.face_outward_on_cantilever:
		return false
	var side: int = _ops.cantilever_side(base_cell)
	if side == 0 and _ops.has_method("_sea_edge_side"):
		side = int(_ops.call("_sea_edge_side", base_cell))
	if side == 0:
		return false
	var outward_dir: String = "right" if side > 0 else "left"
	return outward_dir != card.default_facing


## 设置建造/搬移预览幽灵图（支持分世代换肤与外海水平镜像）。
func set_preview_ghost(card: BlockDefinition, base_cell: Vector2i) -> void:
	_preview_ghost_card = card
	_preview_ghost_cell = base_cell
	if _preview_ghost == null or _preview == null:
		return
	if card == null or _art_whitebox:
		_preview_ghost.visible = false
		_preview_ghost.texture = null
		return
	var tex: Texture2D = resolve_block_preview_texture(card)
	if tex == null:
		_preview_ghost.visible = false
		_preview_ghost.texture = null
		return
	_preview_ghost.texture = tex
	_preview_ghost.size = _preview.size
	var flip_h: bool = false
	if card.face_outward_on_cantilever:
		flip_h = compute_outward_flip_h(base_cell, card)
	elif card.external_mount_floor >= 0 and _ops != null:
		flip_h = _ops.is_right_mount(base_cell)
	_preview_ghost.flip_h = flip_h
	_preview_ghost.visible = _preview.visible


func get_preview_ghost() -> TextureRect:
	return _preview_ghost


func get_preview_ghost_flip_h() -> bool:
	return _preview_ghost != null and _preview_ghost.visible and _preview_ghost.flip_h


## 某个 occupant_id 是否已有视觉实例。
func has_block_visual(occupant_id: int) -> bool:
	return _visuals.has(occupant_id)


## 占格实例被重排（如舷侧外挂槽随扩建外移）后，把既有视觉实例同步到新格坐标。
func sync_block_visual_positions() -> void:
	if _grid == null:
		return
	var cell_size: float = float(_grid.cell_size)
	for key: Variant in _visuals.keys():
		var visual: BlockVisual = _visuals[key] as BlockVisual
		var occupant: GridModel.Occupant = _grid.get_occupant(int(key))
		if visual == null or occupant == null or not is_instance_valid(visual):
			continue
		visual.position = Vector2(occupant.origin) * cell_size
		_sync_mount_visual(visual, occupant, _grid.block_rules.get(occupant.block_type))


func _sync_mount_visual(visual: BlockVisual, occupant: GridModel.Occupant, card: BlockDefinition) -> void:
	if _ops == null or card == null:
		return
	var art := visual.get_ornament()
	if card.face_outward_on_cantilever:
		var flip_h: bool = compute_outward_flip_h(occupant.origin, card)
		if art != null and art.has_method("set_flip_h"):
			art.call("set_flip_h", flip_h)
		elif visual.get_art_sprite() != null:
			visual.get_art_sprite().flip_h = flip_h
		return
	if card.external_mount_floor < 0 or art == null:
		return
	# 原图尖端朝左，右舷以格子中线镜像；根部与窗箱共边，底边落在窗箱下沿。
	var right := _ops.is_right_mount(occupant.origin)
	art.scale.x = -1.0 if right else 1.0
	art.position = Vector2(1.0 if right else 0.0, 0.21) * _grid.cell_size


## —— 屏幕坐标 → 网格坐标（唯一入口）——
##
## 所有鼠标点击与悬停的网格换算都收口在这里，内部经由 Camera2D 逆变换与节点局部坐标
## 换算为网格坐标，确保缩放与中键平移下依然 1:1 精准拾取。
func screen_to_grid() -> Vector2i:
	if _grid == null:
		return Vector2i(-1, -1)
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			return viewport_point_to_grid(vp.get_mouse_position())
	return _grid.world_to_cell(get_local_mouse_position())


## 把视口屏幕坐标（经 Camera2D 逆变换）换算成网格坐标（screen_to_grid 的可测试版本）。
func viewport_point_to_local(point: Vector2) -> Vector2:
	if is_inside_tree():
		var cam := get_viewport().get_camera_2d()
		if cam != null and cam.has_method("screen_to_world"):
			return to_local(cam.call("screen_to_world", point, get_viewport().get_visible_rect().size))
		return get_global_transform_with_canvas().affine_inverse() * point
	return to_local(point)


func viewport_point_to_grid(point: Vector2) -> Vector2i:
	return _grid.world_to_cell(viewport_point_to_local(point)) if _grid != null else Vector2i(-1, -1)


func set_edge_preview(foot: Vector2i, vertical: bool, state: int, removing: bool) -> void:
	if _grid == null or _preview == null:
		return
	if not _grid.is_in_bounds(foot):
		hide_preview()
		return
	var box := _grid.cell_to_world_rect(foot)
	var cs := float(_grid.cell_size)
	var size_px: Vector2 = Vector2(8, box.size.y * 2) if vertical else Vector2(box.size.x, 8)
	var pos_px: Vector2 = box.position - Vector2(4, box.size.y) if vertical else Vector2(box.position.x, box.end.y - 4)
	# 限制在合法船体网格内：1F 最底沿（下方为海面/无下层舱室）不再把预览红线画出船体网格。
	var full: Rect2 = _grid.get_full_bounds()
	var min_px := Vector2(float(full.position.x) * cs, float(full.position.y) * cs)
	var max_px := Vector2(float(full.position.x + full.size.x) * cs, float(full.position.y + full.size.y) * cs)
	if not vertical and _ops != null and not _grid.has_h_edge(foot):
		pos_px.x = box.position.x
		pos_px.y = box.end.y - size_px.y
	pos_px.x = clampf(pos_px.x, min_px.x, maxf(min_px.x, max_px.x - size_px.x))
	pos_px.y = clampf(pos_px.y, min_px.y, maxf(min_px.y, max_px.y - size_px.y))
	_preview.position = pos_px
	_preview.size = size_px
	_preview.self_modulate.a = 1.0
	_preview_mask_cells.clear()
	_preview_mask_layer.visible = false
	_preview_state = state
	_preview_access_warning = false
	_preview_blocking_cells.clear()
	_preview_unreachable_cells.clear()
	if _preview_warn_layer != null and is_instance_valid(_preview_warn_layer):
		_preview_warn_layer.visible = false
	_preview.color = Color("ff424c") if removing or state != PREVIEW_STATE_OK else Color("36ffda")
	_preview_border.visible = false
	_preview.visible = true


## 当前边缘预览框的网格局部像素矩形（自检用；不可见时返回空矩形）。
func get_edge_preview_rect() -> Rect2:
	if _preview == null or not _preview.visible:
		return Rect2()
	return Rect2(_preview.position, _preview.size)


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
	_cell_bounds = _grid.get_full_bounds()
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

	_whitebox_ladder_layer = Node2D.new()
	_whitebox_ladder_layer.name = "WhiteboxLadderLayer"
	_whitebox_ladder_layer.z_index = Z_LAYER.STRUCTURE_BACK
	_whitebox_ladder_layer.visible = _art_whitebox
	_whitebox_ladder_layer.draw.connect(_on_draw_whitebox_ladder_layer)
	_cell_layer.add_child(_whitebox_ladder_layer)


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
	_preview.z_index = 0
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_highlight_layer.add_child(_preview)
	_preview_mask_layer = Node2D.new()
	_preview_mask_layer.visible = false
	_preview_mask_layer.draw.connect(_draw_preview_mask)
	_preview.add_child(_preview_mask_layer)

	_preview_ghost = TextureRect.new()
	_preview_ghost.name = "PreviewGhost"
	_preview_ghost.visible = false
	_preview_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_ghost.modulate = Color(1.0, 1.0, 1.0, 0.58)
	_preview.add_child(_preview_ghost)

	_preview_border = ReferenceRect.new()
	_preview_border.editor_only = false
	_preview_border.border_width = 2.0
	_preview_border.border_color = PREVIEW_BORDER_OK
	_preview_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.add_child(_preview_border)

	_preview_warn_layer = Node2D.new()
	_preview_warn_layer.name = "PreviewAccessWarnLayer"
	_preview_warn_layer.z_index = 1
	_preview_warn_layer.visible = false
	_preview_warn_layer.draw.connect(_on_draw_preview_access_warning)
	_highlight_layer.add_child(_preview_warn_layer)


# —— M2 Step 2：水位渲染层、断电遮罩与塞钱箱警示 ——

## 接入水电核心：视图只读它的分舱与水位，自己不改任何数据。
var _sea_command_overlay: Node2D = null


## 懒加载纯矢量海况/应急指挥覆盖层（零贴图资产，复用本层虚线绘制方法）。
func ensure_sea_command_overlay() -> Node2D:
	if _sea_command_overlay != null and is_instance_valid(_sea_command_overlay):
		return _sea_command_overlay
	_sea_command_overlay = preload("res://scenes/sea_command_overlay.gd").new()
	_sea_command_overlay.name = "SeaCommandOverlay"
	_sea_command_overlay.z_index = Z_LAYER.FOCUS
	add_child(_sea_command_overlay)
	return _sea_command_overlay


func get_sea_command_overlay() -> Node2D:
	return ensure_sea_command_overlay()


func bind_flood_system(flood: FloodSystem) -> void:
	_flood = flood
	refresh_water()
	_refresh_block_art()
	_refresh_redundant_pump_badges()
	_refresh_breaker_buffer_badge()
	_refresh_atmosphere()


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


## 按每个水密分舱的实际水位从分舱底部向上重绘水体矩形，并经由唯一角标总线刷新百分比角标。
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
	_refresh_cabin_badge_rows()


func _update_compartment_water(compartment: FloodSystem.Compartment) -> void:
	if _grid == null:
		return
	var cell_size: float = float(_grid.cell_size)

	var rects: Array = _water_rects.get(compartment.id, [])
	while rects.size() < compartment.cells.size():
		var created: ColorRect = ColorRect.new()
		created.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_water_layer.add_child(created)
		rects.append(created)
	while rects.size() > compartment.cells.size():
		var stale: ColorRect = rects.pop_back()
		if is_instance_valid(stale):
			stale.queue_free()
	_water_rects[compartment.id] = rects

	var lines: Array = _water_surface_lines.get(compartment.id, [])
	while lines.size() < compartment.cells.size():
		var created_line: ColorRect = ColorRect.new()
		created_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		created_line.color = COLOR_WATER_SURFACE
		_water_layer.add_child(created_line)
		lines.append(created_line)
	while lines.size() > compartment.cells.size():
		var stale_line: ColorRect = lines.pop_back()
		if is_instance_valid(stale_line):
			stale_line.queue_free()
	_water_surface_lines[compartment.id] = lines

	var fills := compartment.fills()
	var color := _water_color(compartment.level)
	for i in compartment.cells.size():
		var p := compartment.cells[i]
		var fill: float = fills.get(p, 0.0)
		var rect: ColorRect = rects[i]
		var line: ColorRect = lines[i]
		rect.visible = fill > 0.0
		line.visible = rect.visible and (fill < 1.0 or (compartment.cells.has(p + Vector2i.UP) and not fills.has(p + Vector2i.UP)))
		if rect.visible:
			var box := _grid.cell_to_world_rect(p)
			rect.color = color
			rect.size = Vector2(cell_size, fill * cell_size)
			rect.position = Vector2(box.position.x, box.end.y - rect.size.y)
			line.position = rect.position
			line.size = Vector2(cell_size, minf(2.0, rect.size.y))


# —— 4.5A 每舱唯一角标总线 ——

## 每轮刷新统一核销：递增 generation，按 FloodSystem 只读 WaterDisplayGroup 复用或创建唯一主标签，
## 统一布局 [百分比] → [过载缓冲]（6px 净距固定横排），清除未命中的旧行并重建兼容查询索引。
## 结构欠支徽章由 StructuralSupportOverlay 按真实欠支楼层独立绘制在船体外侧，绝不进入本角标行。
var _fog_mask_active: bool = false
var _fog_revealed_compartments: Dictionary = {}


func set_fog_revealed_compartments(revealed_comp_ids: Dictionary, active: bool) -> void:
	var changed: bool = (_fog_mask_active != active)
	if not changed and active:
		if _fog_revealed_compartments.size() != revealed_comp_ids.size():
			changed = true
		else:
			for k: Variant in revealed_comp_ids.keys():
				if not _fog_revealed_compartments.has(k):
					changed = true
					break
	_fog_mask_active = active
	_fog_revealed_compartments = revealed_comp_ids.duplicate() if active else {}
	if changed:
		_refresh_cabin_badge_rows()


func _refresh_cabin_badge_rows() -> void:
	if _water_label_layer == null:
		_invalidate_all_badge_rows()
		return
	_badge_generation += 1
	if _flood == null:
		_clear_stale_badge_rows({})
		_rebuild_badge_compat_indexes()
		return
	var groups: Array[FloodSystem.WaterDisplayGroup] = _flood.get_water_display_groups()
	var primary_key_by_comp: Dictionary = {}
	for group: FloodSystem.WaterDisplayGroup in groups:
		if not primary_key_by_comp.has(group.compartment_id):
			primary_key_by_comp[group.compartment_id] = group.key
	var buffer_seconds: Dictionary = _compute_buffer_seconds_by_group(groups)
	var active_keys: Dictionary = {}
	var cell_size: float = float(_grid.cell_size) if _grid != null else 64.0
	for group: FloodSystem.WaterDisplayGroup in groups:
		if group.key == "":
			continue
		var anchor: Vector2i = _display_group_anchor_cell(group)
		if anchor.x < 0:
			# 整组完全离开视野：隐藏角标但保留行状态，等待视野回归时复用同一节点。
			continue
		active_keys[group.key] = true
		var row: Dictionary = _badge_rows.get(group.key, {}) as Dictionary
		var main_label: Label = null
		var trend_label: Label = null
		var buffer_label: Label = null
		if row.is_empty():
			main_label = _make_water_label(-1)
			trend_label = main_label.get_node_or_null("TrendLabel") as Label
			_water_label_layer.add_child(main_label)
			row = {
				"key": group.key,
				"main_label": main_label,
				"trend_label": trend_label,
				"buffer_label": null,
				"main_rect": Rect2(),
				"buffer_rect": Rect2(),
			}
			_badge_rows[group.key] = row
		else:
			main_label = row["main_label"] as Label
			trend_label = row["trend_label"] as Label
			buffer_label = row.get("buffer_label", null) as Label
		if main_label == null or not is_instance_valid(main_label):
			main_label = _make_water_label(-1)
			trend_label = main_label.get_node_or_null("TrendLabel") as Label
			_water_label_layer.add_child(main_label)
			row["main_label"] = main_label
			row["trend_label"] = trend_label
		row["generation"] = _badge_generation
		row["compartment_id"] = group.compartment_id
		row["anchor_cell"] = anchor
		row["wet"] = not group.wet_cells.is_empty()
		row["level"] = group.level
		row["cells"] = group.cells
		row["wet_cells"] = group.wet_cells
		row["floor_indices"] = group.floor_indices
		var buffer_sec: float = float(buffer_seconds.get(group.key, 0.0))
		row["buffer_seconds"] = buffer_sec

		var is_wet: bool = not group.wet_cells.is_empty()
		var display_level: float = group.level if is_wet else 0.0
		var fog_hidden_comp: bool = _fog_mask_active and not _fog_revealed_compartments.has(group.compartment_id)
		var tier: int = get_water_warning_tier(display_level)
		main_label.set_meta("compartment_id", group.compartment_id)
		main_label.set_meta("display_group_key", group.key)
		main_label.set_meta("water_tier", tier)
		main_label.set_meta("fog_masked", fog_hidden_comp)

		if fog_hidden_comp:
			if trend_label != null and is_instance_valid(trend_label):
				trend_label.text = ""
				trend_label.visible = false
			if buffer_label != null and is_instance_valid(buffer_label):
				buffer_label.visible = false
			if display_level < 50.0:
				main_label.visible = false
				row["main_rect"] = Rect2()
				row["buffer_rect"] = Rect2()
				continue
			# 高水模糊暗红警示：不暴露精确百分比
			main_label.text = "高水!"
			main_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.72))
			var pulse_box := main_label.get_theme_stylebox("normal") as StyleBoxFlat
			if pulse_box != null:
				pulse_box.bg_color = Color(0.55, 0.10, 0.12, 0.88)
				pulse_box.border_color = Color(0.95, 0.30, 0.28, 0.92)
				pulse_box.content_margin_right = 5.0
			var pulse_a: float = 0.65 + 0.35 * sin(float(Time.get_ticks_msec()) * 0.008)
			main_label.modulate = Color(1.0, 1.0, 1.0, pulse_a)
			main_label.size = Vector2.ZERO
			main_label.size = main_label.get_minimum_size()
			main_label.position = Vector2(
				float(anchor.x) * cell_size + 6.0,
				float(anchor.y) * cell_size + 6.0
			)
			main_label.visible = true
			_layout_cabin_badge_row(row)
			continue

		main_label.modulate = Color.WHITE
		_apply_water_label_tier_style(main_label, tier)

		var trend: int = _flood.get_compartment_trend(group.compartment_id)
		var is_primary_group: bool = str(primary_key_by_comp.get(group.compartment_id, "")) == group.key
		var show_trend: int = trend if (is_wet or is_primary_group) else 0
		var badge: StyleBoxFlat = main_label.get_theme_stylebox("normal") as StyleBoxFlat
		if trend_label != null and is_instance_valid(trend_label):
			if show_trend > 0:
				trend_label.text = "▲"
				trend_label.add_theme_color_override("font_color", WATER_TREND_UP_COLOR)
				trend_label.visible = true
				if badge != null:
					badge.content_margin_right = 18.0
			elif show_trend < 0:
				trend_label.text = "▼"
				trend_label.add_theme_color_override("font_color", WATER_TREND_DOWN_COLOR)
				trend_label.visible = true
				if badge != null:
					badge.content_margin_right = 18.0
			else:
				trend_label.text = ""
				trend_label.visible = false
				if badge != null:
					badge.content_margin_right = 5.0

		main_label.text = "%d%%" % roundi(display_level)
		main_label.size = Vector2.ZERO
		main_label.size = main_label.get_minimum_size()
		if trend_label != null and is_instance_valid(trend_label) and trend_label.visible:
			trend_label.size = trend_label.get_minimum_size()
			trend_label.position = Vector2(
				main_label.size.x - trend_label.size.x - 4.0,
				(main_label.size.y - trend_label.size.y) * 0.5
			)
		main_label.position = Vector2(
			float(anchor.x) * cell_size + 6.0,
			float(anchor.y) * cell_size + 6.0
		)
		main_label.visible = true

		# 过载缓冲第二顺位：同一显示组多个设备取最长剩余时间。
		if buffer_sec > 0.0:
			if buffer_label == null or not is_instance_valid(buffer_label):
				buffer_label = _make_breaker_buffer_row_label()
				_breaker_layer.add_child(buffer_label)
				row["buffer_label"] = buffer_label
			_update_breaker_buffer_row_label(buffer_label, buffer_sec)
			buffer_label.visible = true
		elif buffer_label != null and is_instance_valid(buffer_label):
			buffer_label.visible = false

		_layout_cabin_badge_row(row)
	_clear_stale_badge_rows(active_keys)
	_rebuild_badge_compat_indexes()


func _clear_stale_badge_rows(active_keys: Dictionary) -> void:
	for key: Variant in _badge_rows.keys().duplicate():
		if active_keys.has(key):
			continue
		var row: Dictionary = _badge_rows[key] as Dictionary
		_destroy_badge_row(row)
		_badge_rows.erase(key)


func _invalidate_all_badge_rows() -> void:
	for key: Variant in _badge_rows.keys().duplicate():
		_destroy_badge_row(_badge_rows[key] as Dictionary)
	_badge_rows.clear()
	_water_labels.clear()
	_water_trend_labels.clear()
	_water_basin_labels.clear()
	_water_basin_trends.clear()
	_comp_basin_keys.clear()
	if _breaker_buffer_label != null:
		_breaker_buffer_label = null


func _destroy_badge_row(row: Dictionary) -> void:
	var main_label: Label = row.get("main_label", null) as Label
	_destroy_badge_label(main_label)
	var buffer_label: Label = row.get("buffer_label", null) as Label
	_destroy_badge_label(buffer_label)
	if _breaker_buffer_label == buffer_label:
		_breaker_buffer_label = null


func _destroy_badge_label(label: Label) -> void:
	if label == null or not is_instance_valid(label):
		return
	label.visible = false
	var parent: Node = label.get_parent()
	if parent != null:
		parent.remove_child(label)
	label.queue_free()


## 按真实成员格集合与水盆归属构造整船渲染分组签名（不含水量），
## 供 CabinWaterFX 判断分组是否过期；放这里仅供自检对齐使用。
func get_badge_row_count() -> int:
	return _badge_rows.size()


func _compute_group_signature_for_targets(targets: Dictionary) -> String:
	var parts: Array[String] = []
	var keys: Array = targets.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y if a.y != b.y else a.x < b.x)
	for value: Variant in keys:
		var cell := value as Vector2i
		parts.append("%d:%d" % [cell.y * 1000 + cell.x, int((targets[cell] as Dictionary).basin)])
	return "|".join(parts)


## 视野局部矩形（已按 Camera2D 缩放/平移与 GridView 自身变换换算，并扣除顶部 HUD 遮挡）。
func _visible_badge_local_rect() -> Rect2:
	if not is_inside_tree():
		return Rect2()
	var vp: Viewport = get_viewport()
	if vp == null:
		return Rect2()
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return Rect2()
	var p0: Vector2 = viewport_point_to_local(Vector2.ZERO)
	var p1: Vector2 = viewport_point_to_local(vp_size)
	var rect := Rect2(
		Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y)),
		Vector2(absf(p1.x - p0.x), absf(p1.y - p0.y))
	)
	if rect.size.x <= 0.001 or rect.size.y <= 0.001:
		return Rect2()
	var hud_px: float = SandboxHud.get_total_height()
	if hud_px > 0.0:
		var hud_local: Vector2 = viewport_point_to_local(Vector2(0.0, hud_px))
		rect.position.y = maxf(rect.position.y, hud_local.y)
		rect.size.y = maxf(rect.end.y - rect.position.y, 0.0)
	if rect.size.x <= 0.001 or rect.size.y <= 0.001:
		return Rect2()
	return rect


func _px_per_local() -> float:
	if is_inside_tree():
		var gt: Transform2D = get_global_transform_with_canvas()
		var gt_scale: Vector2 = gt.get_scale()
		var s: float = maxf(absf(gt_scale.x), absf(gt_scale.y))
		if s > 0.001:
			return s
	var local_scale: float = maxf(absf(scale.x), absf(scale.y))
	if local_scale > 0.001:
		return local_scale
	return 1.0


## 优先锚定视野内最左上角真实有水格；其次视野内属于该组的其他有效格；整组离开视野返回 (-1,-1) 隐藏。
## 有水判定严格来自逻辑真实 cell_fills（group.wet_cells），绝不使用 FX 插值水面。
func _display_group_anchor_cell(group: FloodSystem.WaterDisplayGroup) -> Vector2i:
	if group == null or group.cells.is_empty() or _grid == null:
		return Vector2i(-1, -1)
	var vis: Rect2 = _visible_badge_local_rect()
	var has_vis: bool = vis.size.x > 0.001 and vis.size.y > 0.001
	if not group.wet_cells.is_empty():
		var wet_cell: Vector2i = _pick_top_left_visible_cell(group.wet_cells, vis, has_vis)
		if wet_cell.x >= 0:
			return wet_cell
	return _pick_top_left_visible_cell(group.cells, vis, has_vis)


func _pick_top_left_visible_cell(cells: Array[Vector2i], vis: Rect2, has_vis: bool) -> Vector2i:
	var best := Vector2i(-1, -1)
	for cell: Vector2i in cells:
		if has_vis and not vis.intersects(_grid.cell_to_world_rect(cell)):
			continue
		if best.x < 0 or cell.y < best.y or (cell.y == best.y and cell.x < best.x):
			best = cell
	return best


## 过载缓冲归属：按 circuit_state(cell) > 0 的设备所在显示组归并，同组取最长剩余时间。
func _compute_buffer_seconds_by_group(groups: Array[FloodSystem.WaterDisplayGroup]) -> Dictionary:
	var result: Dictionary = {}
	if _flood == null:
		return result
	var cell_to_key: Dictionary = {}
	var comp_to_key: Dictionary = {}
	for group: FloodSystem.WaterDisplayGroup in groups:
		comp_to_key[group.compartment_id] = group.key
		for cell: Vector2i in group.cells:
			cell_to_key[cell] = group.key
	var cells_to_check: Dictionary = {}
	for p: Vector2i in _flood.get_sources().keys():
		cells_to_check[p] = true
	for load_cell: Variant in _flood.get_load_cells():
		if load_cell is Vector2i:
			cells_to_check[load_cell as Vector2i] = true
	for cell_var: Variant in cells_to_check.keys():
		var cell: Vector2i = cell_var as Vector2i
		var seconds_left: float = _flood.circuit_state(cell)
		if seconds_left <= 0.0:
			continue
		var group_key: String = str(cell_to_key.get(cell, ""))
		if group_key == "":
			var comp: FloodSystem.Compartment = _flood.get_compartment_at(cell)
			if comp != null:
				group_key = str(comp_to_key.get(comp.id, ""))
		if group_key == "":
			continue
		if seconds_left > float(result.get(group_key, 0.0)):
			result[group_key] = seconds_left
	return result


func _make_breaker_buffer_row_label() -> Label:
	var label: Label = Label.new()
	label.name = "BreakerBufferBadge"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("outline_size", 2)
	var badge: StyleBoxFlat = StyleBoxFlat.new()
	badge.bg_color = Color(0.10, 0.28, 0.46, 0.92)
	badge.border_color = Color(0.50, 0.85, 1.0, 0.90)
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(4)
	badge.content_margin_left = 6.0
	badge.content_margin_right = 6.0
	badge.content_margin_top = 2.0
	badge.content_margin_bottom = 2.0
	label.add_theme_stylebox_override("normal", badge)
	label.visible = false
	return label


func _update_breaker_buffer_row_label(label: Label, seconds_left: float) -> void:
	if label == null or not is_instance_valid(label) or _flood == null:
		return
	label.text = "过载缓冲 %.1fs" % seconds_left
	var badge: StyleBoxFlat = label.get_theme_stylebox("normal") as StyleBoxFlat
	if badge != null:
		if seconds_left <= 5.0:
			badge.bg_color = Color(0.52, 0.24, 0.05, 0.94)
			badge.border_color = Color(1.0, 0.68, 0.22, 0.96)
		else:
			badge.bg_color = Color(0.10, 0.28, 0.46, 0.92)
			badge.border_color = Color(0.50, 0.85, 1.0, 0.90)
	# 预留稳定文字宽度（以最大缓冲时长量宽），避免倒计时每 0.1s 抖动。
	var reserve_sec: float = maxf(_flood.get_value("overload_buffer_sec"), seconds_left)
	var reserve_text: String = "过载缓冲 %.1fs" % reserve_sec
	label.custom_minimum_size = Vector2.ZERO
	var prev_text: String = label.text
	label.text = reserve_text
	var reserved_size: Vector2 = label.get_minimum_size()
	label.text = prev_text
	var cur_size: Vector2 = label.get_minimum_size()
	var stable_size := Vector2(maxf(reserved_size.x, cur_size.x), maxf(reserved_size.y, cur_size.y))
	label.custom_minimum_size = stable_size
	label.size = stable_size


## 唯一室内角标行布局：主百分比 → 过载缓冲，固定横排、垂直居中、净距 >= 6 屏幕像素；
## 右侧限定在视野内且不得超过该层船体室内右外沿（结构欠支徽章独立绘制在船体外侧），
## 空间不足时整体左移整行，绝不把徽章换行、挪到其他舱室或与外侧结构欠支徽章重叠。
func _layout_cabin_badge_row(row: Dictionary) -> void:
	var main_label: Label = row.get("main_label", null) as Label
	if main_label == null or not is_instance_valid(main_label):
		return
	var px_scale: float = _px_per_local()
	var gap_local: float = 6.0 / maxf(px_scale, 0.01)
	var main_rect := Rect2(main_label.position, main_label.size)
	var buffer_rect := Rect2()
	var cursor_x: float = main_rect.end.x + gap_local
	var buffer_label: Label = row.get("buffer_label", null) as Label
	var buffer_sec: float = float(row.get("buffer_seconds", 0.0))
	if buffer_sec > 0.0 and buffer_label != null and is_instance_valid(buffer_label):
		var b_size: Vector2 = buffer_label.size if buffer_label.size.x > 0.0 else buffer_label.get_minimum_size()
		var y: float = main_rect.position.y + (main_rect.size.y - b_size.y) * 0.5
		buffer_rect = Rect2(Vector2(cursor_x, y), b_size)
	# 左侧净距与右侧净距均按屏幕像素换算；右侧同时受视野与船体室内右外沿约束。
	var last_end_x: float = main_rect.end.x
	if buffer_rect.size.x > 0.0:
		last_end_x = maxf(last_end_x, buffer_rect.end.x)
	var vis: Rect2 = _visible_badge_local_rect()
	var pad_local: float = 4.0 / maxf(px_scale, 0.01)
	var right_limit: float = INF
	if vis.size.x > 0.001:
		right_limit = minf(right_limit, vis.end.x - pad_local)
	var anchor_cell: Vector2i = row.get("anchor_cell", Vector2i(-1, -1)) as Vector2i
	var hull_right: float = _hull_interior_right_local(anchor_cell.y) if anchor_cell.x >= 0 else -1.0
	if hull_right > 0.0:
		right_limit = minf(right_limit, hull_right - pad_local)
	if right_limit < INF and last_end_x > right_limit:
		var shift: float = last_end_x - right_limit
		main_rect.position.x -= shift
		buffer_rect.position.x -= shift
	if vis.size.x > 0.001:
		var left_limit: float = vis.position.x + pad_local
		if main_rect.position.x < left_limit:
			var shift_right: float = left_limit - main_rect.position.x
			main_rect.position.x += shift_right
			buffer_rect.position.x += shift_right
	main_label.position = main_rect.position
	if buffer_rect.size.x > 0.0 and buffer_label != null and is_instance_valid(buffer_label):
		buffer_label.position = buffer_rect.position
		row["buffer_rect"] = buffer_rect
	else:
		row["buffer_rect"] = Rect2()
	row["main_rect"] = main_rect
	if buffer_label != null and is_instance_valid(buffer_label) and buffer_sec > 0.0:
		buffer_label.visible = true


## 某行所属甲板船体室内区域的最右侧外沿（视图局部 x 像素）：该层最右已建舱格的右边缘。
## 外侧舷窗/结构欠支徽章位于其右侧，保证室内角标不侵入船体外侧区域。
func _hull_interior_right_local(row_y: int) -> float:
	if _grid == null:
		return -1.0
	var deck_index: int = _grid.deck_index(row_y)
	var deck: M2DeckOps.DeckInfo = _ops.get_deck_at_row(row_y) if _ops != null else null
	var row_top: int = deck.window_row if deck != null else (row_y - 1)
	var row_bottom: int = deck.floor_row if deck != null else row_y
	var max_x: int = -1
	for y: int in [row_top, row_bottom]:
		if not _grid.is_in_bounds(Vector2i(0, y)):
			continue
		for x: int in range(_grid.width - 1, -1, -1):
			var cell_type: int = _grid.get_cell_type(Vector2i(x, y))
			if cell_type == GridModel.CellType.FLOOR or cell_type == GridModel.CellType.LADDER:
				max_x = maxi(max_x, x)
				break
	if max_x < 0:
		return -1.0
	if deck_index < 0:
		return -1.0
	return float(max_x + 1) * float(_grid.cell_size)


func _rebuild_badge_compat_indexes() -> void:
	_water_labels.clear()
	_water_trend_labels.clear()
	_water_basin_labels.clear()
	_water_basin_trends.clear()
	_comp_basin_keys.clear()
	_breaker_buffer_label = null
	var best_buffer_sec: float = 0.0
	var comp_keys: Dictionary = {}
	var comp_primary_wet: Dictionary = {}
	for key: Variant in _badge_rows.keys():
		var row: Dictionary = _badge_rows[key] as Dictionary
		var comp_id: int = int(row.get("compartment_id", -1))
		if comp_id < 0:
			continue
		var main_label: Label = row.get("main_label", null) as Label
		if main_label == null or not is_instance_valid(main_label):
			continue
		_water_basin_labels[key] = main_label
		var trend_label: Label = row.get("trend_label", null) as Label
		if trend_label != null and is_instance_valid(trend_label):
			_water_basin_trends[key] = trend_label
		if not comp_keys.has(comp_id):
			comp_keys[comp_id] = []
		(comp_keys[comp_id] as Array).append(key)
		# 主查询索引优先选有水显示组，其次任意首个有效组。
		var is_wet: bool = bool(row.get("wet", false))
		var is_primary: bool = not _water_labels.has(comp_id)
		if is_primary:
			comp_primary_wet[comp_id] = is_wet
		elif is_wet and not bool(comp_primary_wet.get(comp_id, false)):
			is_primary = true
		if is_primary:
			_water_labels[comp_id] = main_label
			_water_trend_labels[comp_id] = trend_label
			comp_primary_wet[comp_id] = is_wet
		var buffer_label: Label = row.get("buffer_label", null) as Label
		var buffer_sec: float = float(row.get("buffer_seconds", 0.0))
		if buffer_label != null and is_instance_valid(buffer_label) and buffer_label.visible and buffer_sec > best_buffer_sec:
			best_buffer_sec = buffer_sec
			_breaker_buffer_label = buffer_label
	for comp_id: Variant in comp_keys.keys():
		_comp_basin_keys[comp_id] = comp_keys[comp_id]


func _make_water_label(compartment_id: int = -1) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", WATER_LABEL_FONT_SIZE)
	label.add_theme_color_override("font_color", WATER_TEXT_COLOR)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.90))
	label.add_theme_constant_override("outline_size", 2)
	var badge: StyleBoxFlat = StyleBoxFlat.new()
	badge.bg_color = WATER_BADGE_BG
	badge.border_color = WATER_BADGE_BORDER
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(4)
	badge.content_margin_left = 5.0
	badge.content_margin_right = 5.0
	badge.content_margin_top = 1.0
	badge.content_margin_bottom = 1.0
	label.add_theme_stylebox_override("normal", badge)

	var trend_label: Label = Label.new()
	trend_label.name = "TrendLabel"
	trend_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trend_label.add_theme_font_size_override("font_size", WATER_LABEL_FONT_SIZE)
	trend_label.add_theme_color_override("font_color", WATER_TREND_UP_COLOR)
	trend_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	trend_label.add_theme_constant_override("outline_size", 2)
	trend_label.visible = false
	label.add_child(trend_label)
	if compartment_id >= 0:
		_water_trend_labels[compartment_id] = trend_label
	return label


## 按 FLOOD_CONFIG 阈值划分水位预警档位（0=<30%，1=30~54%，2=55~64%，3=65~79%，4=>=80%）。
func get_water_warning_tier(level: float) -> int:
	var wading: float = _flood.get_value("wading_threshold") if _flood != null else float(FloodSystem.FLOOD_CONFIG["wading_threshold"])
	var trip: float = _flood.get_value("breaker_trip_threshold") if _flood != null else float(FloodSystem.FLOOD_CONFIG["breaker_trip_threshold"])
	var dawn: float = _flood.get_value("dawn_damage_threshold") if _flood != null else float(FloodSystem.FLOOD_CONFIG["dawn_damage_threshold"])
	if level >= dawn:
		return 4
	if level >= trip:
		return 3
	if level >= WATER_APPROACH_TRIP_THRESHOLD:
		return 2
	if level >= wading:
		return 1
	return 0


func _apply_water_label_tier_style(label: Label, tier: int) -> void:
	if label == null:
		return
	var badge: StyleBoxFlat = label.get_theme_stylebox("normal") as StyleBoxFlat
	var bg_color: Color = WATER_BADGE_BG
	var border_color: Color = WATER_BADGE_BORDER
	var text_color: Color = WATER_TEXT_COLOR
	var border_width: int = 1
	match tier:
		1:
			bg_color = WATER_TIER1_BG
			border_color = WATER_TIER1_BORDER
			text_color = WATER_TIER1_TEXT
		2:
			bg_color = WATER_TIER2_BG
			border_color = WATER_TIER2_BORDER
			text_color = WATER_TIER2_TEXT
		3:
			bg_color = WATER_TIER3_BG
			border_color = WATER_TIER3_BORDER
			text_color = WATER_TIER3_TEXT
		4:
			bg_color = WATER_TIER4_BG
			border_color = WATER_TIER4_BORDER
			text_color = WATER_TIER4_TEXT
			border_width = 2
	label.add_theme_color_override("font_color", text_color)
	if badge != null:
		badge.bg_color = bg_color
		badge.border_color = border_color
		badge.set_border_width_all(border_width)


func _free_compartment_water(compartment_id: int) -> void:
	if _water_rects.has(compartment_id):
		var rects: Array = _water_rects[compartment_id]
		for value: Variant in rects:
			var rect: ColorRect = value as ColorRect
			if is_instance_valid(rect):
				rect.queue_free()
		_water_rects.erase(compartment_id)
	if _water_surface_lines.has(compartment_id):
		var lines: Array = _water_surface_lines[compartment_id]
		for value: Variant in lines:
			var line: ColorRect = value as ColorRect
			if is_instance_valid(line):
				line.queue_free()
		_water_surface_lines.erase(compartment_id)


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
	for key: Variant in _visuals.keys():
		var visual: BlockVisual = _visuals[key]
		if is_instance_valid(visual):
			var occ: GridModel.Occupant = _grid.get_occupant(int(key)) if _grid != null else null
			visual.set_powered(not tripped and not _is_pump_redundant(occ))
	_rebuild_breaker_alert()
	_refresh_breaker_buffer_badge()
	# 抽水泵等带电方块的贴图随通电与超限冗余状态切换。
	_refresh_block_art()
	_refresh_redundant_pump_badges()
	_refresh_atmosphere()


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
		# 内部保持完全透明（alpha = 0.0），仅通过外描边与四角 L 形卡角警示，绝不遮挡塞钱箱与主角。
		frame.color = Color(COLOR_BREAKER_ALERT.r, COLOR_BREAKER_ALERT.g, COLOR_BREAKER_ALERT.b, 0.0)
		frame.position = Vector2(float(cell.x) * cell_size + 2.0, float(cell.y) * cell_size + 2.0)
		frame.size = Vector2(cell_size - 4.0, cell_size - 4.0)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var outline: ReferenceRect = ReferenceRect.new()
		outline.editor_only = false
		outline.border_color = COLOR_BREAKER_ALERT
		outline.border_width = BREAKER_FRAME_BORDER_WIDTH
		outline.size = frame.size
		outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(outline)

		_add_breaker_corner_accents(frame, frame.size)
		_breaker_layer.add_child(frame)
		_breaker_frames.append(frame)

	var breaker_cells: Array[Vector2i] = _flood.get_breaker_cells()
	if breaker_cells.is_empty():
		return
	var anchor: Vector2i = breaker_cells[0]
	_breaker_bar_bg = ColorRect.new()
	_breaker_bar_bg.color = Color(0.05, 0.06, 0.09, 0.88)
	_breaker_bar_bg.position = Vector2(float(anchor.x) * cell_size + 2.0, float(anchor.y) * cell_size - BREAKER_BAR_HEIGHT - 4.0)
	_breaker_bar_bg.size = Vector2(cell_size - 4.0, BREAKER_BAR_HEIGHT)
	_breaker_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breaker_layer.add_child(_breaker_bar_bg)

	_breaker_bar_fill = ColorRect.new()
	_breaker_bar_fill.color = Color(0.35, 0.98, 0.48, 1.0)
	_breaker_bar_fill.size = Vector2(0.0, BREAKER_BAR_HEIGHT)
	_breaker_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breaker_bar_bg.add_child(_breaker_bar_fill)

	var bar_border: ReferenceRect = ReferenceRect.new()
	bar_border.editor_only = false
	bar_border.border_color = Color(0.95, 0.97, 1.0, 0.85)
	bar_border.border_width = 1.0
	bar_border.size = _breaker_bar_bg.size
	bar_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breaker_bar_bg.add_child(bar_border)
	refresh_breaker_progress()


func _process(delta: float) -> void:
	if edges != null and not _grid.bulkheads.is_empty():
		var centers: Array[Vector2] = []
		if is_instance_valid(_art_player_ref):
			centers.append(_art_player_ref.get_body_center())
		if is_instance_valid(_crew_layer):
			for actor in _crew_layer.get_children():
				if actor is CompanionActor:
					centers.append(actor.position)
		edges.advance(delta, centers)
	_flash_time += delta
	if _power_flash_timer > 0.0:
		_power_flash_timer = maxf(_power_flash_timer - delta, 0.0)
	# 立绘跟随每帧更新（与断电表现无关）。
	_update_player_art()
	# 背景铺满视口：窗口尺寸变化时自动跟随。
	_update_backdrop_fit()
	# 轻量 [E] 意图浮动提示每帧同步。
	_update_interact_prompt()
	_refresh_pump_impairment_badges()
	# 相机平移/缩放/窗口变化时重新计算角标锚点与整行布局；不再将过载缓冲钉到 breakers[0]。
	_update_badge_anchor_for_view()
	_update_water_danger_pulse()
	_update_feedback_visuals()
	_update_atmosphere_layers()
	if not _power_tripped:
		return
	var pulse: float = 0.50 + 0.50 * sin(_flash_time * BREAKER_FLASH_SPEED)
	for frame: ColorRect in _breaker_frames:
		if is_instance_valid(frame):
			frame.modulate.a = pulse
	refresh_breaker_progress()


func _add_breaker_corner_accents(parent: Control, box_size: Vector2) -> void:
	var arm: float = 9.0
	var thick: float = 2.5
	var segments: Array[Rect2] = [
		Rect2(Vector2(0.0, 0.0), Vector2(arm, thick)),
		Rect2(Vector2(0.0, 0.0), Vector2(thick, arm)),
		Rect2(Vector2(box_size.x - arm, 0.0), Vector2(arm, thick)),
		Rect2(Vector2(box_size.x - thick, 0.0), Vector2(thick, arm)),
		Rect2(Vector2(0.0, box_size.y - thick), Vector2(arm, thick)),
		Rect2(Vector2(0.0, box_size.y - arm), Vector2(thick, arm)),
		Rect2(Vector2(box_size.x - arm, box_size.y - thick), Vector2(arm, thick)),
		Rect2(Vector2(box_size.x - thick, box_size.y - arm), Vector2(thick, arm)),
	]
	for seg: Rect2 in segments:
		var corner: ColorRect = ColorRect.new()
		corner.color = COLOR_BREAKER_CORNER
		corner.position = seg.position
		corner.size = seg.size
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(corner)


## >= 80% 黎明扣耐久红线：水位标签边框轻度呼吸高亮。
func _update_water_danger_pulse() -> void:
	var wave: float = 0.5 + 0.5 * sin(_flash_time * 5.0)
	for key: Variant in _badge_rows.keys():
		var row: Dictionary = _badge_rows[key] as Dictionary
		var label: Label = row.get("main_label", null) as Label
		if label == null or not is_instance_valid(label) or not label.visible:
			continue
		if int(label.get_meta("water_tier", 0)) < 4:
			continue
		var badge: StyleBoxFlat = label.get_theme_stylebox("normal") as StyleBoxFlat
		if badge != null:
			badge.border_color = WATER_TIER4_BORDER.lerp(WATER_TIER4_BORDER_BRIGHT, wave)


func _update_badge_anchor_for_view() -> void:
	if _flood == null or _water_label_layer == null:
		return
	var vis: Rect2 = _visible_badge_local_rect()
	var key: String = "%.2f,%.2f,%.2f,%.2f|%.4f" % [vis.position.x, vis.position.y, vis.size.x, vis.size.y, _px_per_local()]
	if key == _last_badge_view_key:
		return
	_last_badge_view_key = key
	_refresh_cabin_badge_rows()


## 按水电核心的合闸进度刷新塞钱箱读条（视图零状态，归零时同步隐藏读条）。
func refresh_breaker_progress() -> void:
	if _breaker_bar_fill == null or not is_instance_valid(_breaker_bar_fill):
		return
	if _breaker_bar_bg == null or not is_instance_valid(_breaker_bar_bg) or _flood == null:
		return
	var width: float = _breaker_bar_bg.size.x
	var progress: float = clampf(_flood.get_breaker_reset_progress(), 0.0, 1.0)
	var show_bar: bool = _power_tripped and progress > 0.001
	_breaker_bar_bg.visible = show_bar
	_breaker_bar_fill.size = Vector2(
		width * progress if show_bar else 0.0,
		BREAKER_BAR_HEIGHT
	)


func _on_flood_updated(_max_level: float, _tripped: bool) -> void:
	refresh_water()


func _on_topology_changed(_count: int) -> void:
	# 拓扑变化立即失效旧角标（隐藏 + 移出场景树 + queue_free），再按新显示组重建。
	_invalidate_all_badge_rows()
	_last_badge_view_key = ""
	refresh_water()
	_rebuild_breaker_alert()
	_refresh_block_art()
	_refresh_redundant_pump_badges()
	_refresh_atmosphere()
	_update_feedback_visuals()


func _on_breaker_tripped() -> void:
	set_power_tripped(true)


func _on_breaker_reset() -> void:
	if _current_phase == GameCycle.Phase.NIGHT and not _art_whitebox:
		_power_flash_timer = POWER_RECOVERY_FLASH_SEC
	set_power_tripped(false)


func _on_overload_buffer_updated(_seconds_left: float) -> void:
	_refresh_breaker_buffer_badge()


func _build_breaker_buffer_label() -> void:
	# 4.5A：过载缓冲胶囊由唯一角标总线按显示组动态创建，不再预先挂一个依附 breakers[0] 的单例标签。
	pass


func _refresh_breaker_buffer_badge() -> void:
	if _flood == null or _grid == null:
		return
	_refresh_cabin_badge_rows()


func _build_interact_prompt() -> void:
	if _interact_prompt_layer == null:
		return
	_interact_prompt_label = Label.new()
	_interact_prompt_label.name = "InteractPromptBadge"
	_interact_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_prompt_label.add_theme_font_size_override("font_size", 11)
	_interact_prompt_label.add_theme_color_override("font_color", Color(0.99, 0.98, 0.94, 1.0))
	_interact_prompt_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_interact_prompt_label.add_theme_constant_override("outline_size", 3)
	var badge: StyleBoxFlat = StyleBoxFlat.new()
	badge.bg_color = Color(0.07, 0.09, 0.14, 0.92)
	badge.border_color = Color(0.96, 0.84, 0.40, 0.95)
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(5)
	badge.content_margin_left = 6.0
	badge.content_margin_right = 6.0
	badge.content_margin_top = 2.0
	badge.content_margin_bottom = 2.0
	_interact_prompt_label.add_theme_stylebox_override("normal", badge)
	_interact_prompt_label.visible = false
	_interact_prompt_layer.add_child(_interact_prompt_label)
	if _pump_impairment_layer == null:
		_pump_impairment_layer = Node2D.new()
		_pump_impairment_layer.name = "PumpImpairmentLayer"
		_interact_prompt_layer.add_child(_pump_impairment_layer)


## 实时刷新顶层 [E]/[G] 交互意图胶囊提示：E 专注抢修/合闸/舀水，G 独立穿越隙间。
func _update_interact_prompt() -> void:
	if _interact_prompt_label == null or not is_instance_valid(_interact_prompt_label):
		return
	var player: Player = _resolve_player()
	if player == null or not player.is_active() or _grid == null:
		_interact_prompt_label.visible = false
		return
	var intent: Dictionary = player.resolve_interact_intent(_resolve_hazard_manager())
	var kind: StringName = intent.get("kind", &"none") as StringName
	var g_hint: String = player.get_portal_crossing_hint() if player.has_method("get_portal_crossing_hint") else ""
	if kind == &"none" and g_hint == "":
		_interact_prompt_label.visible = false
		return
	var target_cell: Vector2i = intent.get("cell", player.get_interaction_cell()) as Vector2i
	var label_text: String = str(intent.get("label", "")) if kind != &"none" else ""
	if g_hint != "":
		label_text = (label_text + "  " + g_hint).strip_edges() if label_text != "" else g_hint
	_interact_prompt_label.text = label_text
	var badge: StyleBoxFlat = _interact_prompt_label.get_theme_stylebox("normal") as StyleBoxFlat
	if badge != null:
		match kind:
			&"breaker":
				badge.bg_color = Color(0.16, 0.11, 0.04, 0.94)
				badge.border_color = Color(1.0, 0.82, 0.28, 0.98)
			&"hazard":
				badge.bg_color = Color(0.14, 0.08, 0.06, 0.94)
				badge.border_color = Color(1.0, 0.56, 0.24, 0.96)
			&"pump_clear":
				badge.bg_color = Color(0.06, 0.16, 0.22, 0.94)
				badge.border_color = Color(0.55, 0.88, 1.0, 0.98)
			&"bail":
				badge.bg_color = Color(0.06, 0.13, 0.20, 0.92)
				badge.border_color = Color(0.42, 0.88, 1.0, 0.95)
			_:
				if g_hint != "":
					badge.bg_color = Color(0.12, 0.07, 0.20, 0.92)
					badge.border_color = Color(0.82, 0.52, 1.0, 0.95)
	_interact_prompt_label.size = Vector2.ZERO
	_interact_prompt_label.size = _interact_prompt_label.get_minimum_size()

	var cell_size: float = float(_grid.cell_size)
	var extra_y: float = 0.0
	if kind == &"breaker" and _power_tripped:
		extra_y = BREAKER_BAR_HEIGHT + 8.0
	elif kind == &"bail" and player.is_bailing():
		extra_y = 20.0
	var local_pos: Vector2 = Vector2(
		(float(target_cell.x) + 0.5) * cell_size - _interact_prompt_label.size.x * 0.5,
		float(target_cell.y) * cell_size - _interact_prompt_label.size.y - 4.0 - extra_y
	)
	_interact_prompt_label.position = _clamp_local_label_to_viewport(_interact_prompt_label, local_pos)
	_interact_prompt_label.visible = true


## 受阻水泵状态徽标：冰蓝（结霜）/藻绿（缠藻）标签 + 实时清理进度条，零具体天气 ID。
func _ensure_pump_impairment_badge(cell: Vector2i) -> Dictionary:
	var root := Control.new()
	root.name = "PumpImpairment_%d_%d" % [cell.x, cell.y]
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("outline_size", 3)
	root.add_child(label)
	var bar_bg := ColorRect.new()
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.position = Vector2(0.0, 15.0)
	bar_bg.size = Vector2(46.0, 5.0)
	bar_bg.color = Color(0.05, 0.08, 0.12, 0.86)
	root.add_child(bar_bg)
	var bar_fill := ColorRect.new()
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_fill.position = Vector2(1.0, 1.0)
	bar_fill.size = Vector2(0.0, 3.0)
	bar_fill.color = Color(0.55, 0.82, 1.0, 0.96)
	bar_bg.add_child(bar_fill)
	var entry: Dictionary = {"root": root, "label": label, "bar_bg": bar_bg, "bar_fill": bar_fill}
	_pump_impairment_badges[cell] = entry
	if _pump_impairment_layer != null:
		_pump_impairment_layer.add_child(root)
	return entry


func _refresh_pump_impairment_badges() -> void:
	if _pump_impairment_layer == null or _grid == null:
		return
	var active_cells: Dictionary = {}
	if _flood != null and _flood.has_method("get_impaired_pump_cells"):
		for cell: Vector2i in _flood.get_impaired_pump_cells():
			var imp: Dictionary = _flood.get_pump_impairment(cell)
			if imp.is_empty():
				continue
			active_cells[cell] = true
			var entry: Dictionary = _pump_impairment_badges.get(cell, {}) as Dictionary
			if entry.is_empty():
				entry = _ensure_pump_impairment_badge(cell)
			var label: Label = entry["label"] as Label
			var root: Control = entry["root"] as Control
			label.text = str(imp.get("label", ""))
			label.size = Vector2.ZERO
			label.size = label.get_minimum_size()
			var kind_s := str(imp.get("kind", ""))
			var kind_color := Color(1.0, 0.82, 0.36, 0.96)
			if kind_s == "frost":
				kind_color = Color(0.56, 0.83, 1.0, 0.96)
			elif kind_s == "algae":
				kind_color = Color(0.46, 0.86, 0.54, 0.96)
			label.add_theme_color_override("font_color", kind_color)
			var bar_fill: ColorRect = entry["bar_fill"] as ColorRect
			bar_fill.color = kind_color
			var progress: float = clampf(float(imp.get("clear_progress", 0.0)), 0.0, 1.0)
			bar_fill.size = Vector2(44.0 * progress, 3.0)
			var cell_size: float = float(_grid.cell_size)
			var w: float = maxf(label.size.x, 46.0)
			root.size = Vector2(w, 20.0)
			root.position = Vector2(
				(float(cell.x) + 0.5) * cell_size - w * 0.5,
				float(cell.y) * cell_size - 22.0
			)
			root.visible = true
	for key_var: Variant in _pump_impairment_badges.keys().duplicate():
		if active_cells.has(key_var):
			continue
		var stale: Dictionary = _pump_impairment_badges[key_var] as Dictionary
		var stale_root: Control = stale.get("root", null) as Control
		if stale_root != null and is_instance_valid(stale_root):
			stale_root.queue_free()
		_pump_impairment_badges.erase(key_var)


func get_pump_impairment_badge_count() -> int:
	var count: int = 0
	for entry_var: Variant in _pump_impairment_badges.values():
		var entry: Dictionary = entry_var as Dictionary
		var root: Control = entry.get("root", null) as Control
		if root != null and is_instance_valid(root) and root.visible:
			count += 1
	return count


func get_pump_impairment_badge_text(cell: Vector2i) -> String:
	if not _pump_impairment_badges.has(cell):
		return ""
	var entry: Dictionary = _pump_impairment_badges[cell] as Dictionary
	var label: Label = entry.get("label", null) as Label
	if label == null or not is_instance_valid(label):
		return ""
	return label.text


func is_pump_impairment_badge_visible(cell: Vector2i) -> bool:
	if not _pump_impairment_badges.has(cell):
		return false
	var entry: Dictionary = _pump_impairment_badges[cell] as Dictionary
	var root: Control = entry.get("root", null) as Control
	return root != null and is_instance_valid(root) and root.visible


func _clamp_local_label_to_viewport(label: Label, local_pos: Vector2) -> Vector2:
	if not is_inside_tree():
		return local_pos
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return local_pos
	var vp: Viewport = get_viewport()
	var cam: Camera2D = vp.get_camera_2d() if vp != null else null
	if cam != null:
		var vis_rect: Rect2 = _get_visible_world_rect()
		var cam_zoom: float = maxf(cam.zoom.x, 0.01)
		var pad_world: float = 6.0 / cam_zoom
		var top_world: float = vis_rect.position.y + (SandboxHud.get_total_height() + 4.0) / cam_zoom
		var world_pos: Vector2 = to_global(local_pos)
		var max_wx: float = maxf(vis_rect.position.x + pad_world, vis_rect.end.x - label.size.x - pad_world)
		var max_wy: float = maxf(top_world, vis_rect.end.y - label.size.y - pad_world)
		world_pos.x = clampf(world_pos.x, vis_rect.position.x + pad_world, max_wx)
		world_pos.y = clampf(world_pos.y, top_world, max_wy)
		return to_local(world_pos)
	var sx: float = scale.x if absf(scale.x) > 0.001 else 1.0
	var sy: float = scale.y if absf(scale.y) > 0.001 else 1.0
	var screen_w: float = label.size.x * absf(sx)
	var screen_h: float = label.size.y * absf(sy)
	var top_limit: float = SandboxHud.get_total_height() + 4.0
	var screen_pos: Vector2 = position + Vector2(local_pos.x * sx, local_pos.y * sy)
	var max_x: float = maxf(6.0, viewport_size.x - screen_w - 6.0)
	var max_y: float = maxf(top_limit, viewport_size.y - screen_h - 6.0)
	screen_pos.x = clampf(screen_pos.x, 6.0, max_x)
	screen_pos.y = clampf(screen_pos.y, top_limit, max_y)
	return Vector2((screen_pos.x - position.x) / sx, (screen_pos.y - position.y) / sy)


## 停电遮罩当前是否显示（自检与调试用）。
func is_power_outage_shown() -> bool:
	return _outage_rect != null and _outage_rect.visible


## 当前水体矩形数量（自检与调试用）。
func get_water_rect_count() -> int:
	var total: int = 0
	for key: Variant in _water_rects.keys():
		total += (_water_rects[key] as Array).size()
	return total


## 某个分舱是否至少有一个可见水体矩形（自检用）。
func has_visible_water_rect(compartment_id: int) -> bool:
	if not _water_rects.has(compartment_id):
		return false
	for value: Variant in (_water_rects[compartment_id] as Array):
		var rect: ColorRect = value as ColorRect
		if is_instance_valid(rect) and rect.visible and rect.size.y > 0.0:
			return true
	return false


## 某个分舱是否至少有一条可见水面线（自检用）。
func has_visible_water_surface_line(compartment_id: int) -> bool:
	if not _water_surface_lines.has(compartment_id):
		return false
	for value: Variant in (_water_surface_lines[compartment_id] as Array):
		var line: ColorRect = value as ColorRect
		if is_instance_valid(line) and line.visible and line.size.y > 0.0:
			return true
	return false


## 某个分舱主水位百分比标签坐标（自检用）；从唯一角标总线读取可见有效标签。
func get_water_label_position(compartment_id: int) -> Vector2:
	var label: Label = _water_labels.get(compartment_id, null) as Label
	if label == null or not is_instance_valid(label) or not label.visible:
		return Vector2(-9999.0, -9999.0)
	return label.position


## 某个分舱主水位百分比标签矩形（视图局部坐标，自检与角标布局用）。
func get_water_label_rect(compartment_id: int) -> Rect2:
	var label: Label = _water_labels.get(compartment_id, null) as Label
	if label == null or not is_instance_valid(label) or not label.visible:
		return Rect2()
	var size: Vector2 = label.size if label.size.x > 0.0 and label.size.y > 0.0 else label.get_minimum_size()
	return Rect2(label.position, size)


## 当前全部可见水位百分比标签矩形（视图局部坐标，仅来自唯一角标总线有效行）。
func get_water_label_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for key: Variant in _badge_rows.keys():
		var row: Dictionary = _badge_rows[key] as Dictionary
		var label: Label = row.get("main_label", null) as Label
		if label == null or not is_instance_valid(label) or not label.visible:
			continue
		var rect: Rect2 = row.get("main_rect", Rect2()) as Rect2
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			rect = Rect2(label.position, label.size if label.size.x > 0.0 else label.get_minimum_size())
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			result.append(rect)
	return result


## 当前全部可见水位百分比标签控件（只读查询）。
func get_all_water_labels() -> Array[Label]:
	var result: Array[Label] = []
	for key: Variant in _badge_rows.keys():
		var row: Dictionary = _badge_rows[key] as Dictionary
		var label: Label = row.get("main_label", null) as Label
		if label != null and is_instance_valid(label) and label.visible:
			result.append(label)
	return result


## 某个分舱按显示组划分的标签信息（自检用）。
func get_water_basin_label_info(compartment_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key: Variant in _badge_rows.keys():
		var row: Dictionary = _badge_rows[key] as Dictionary
		if int(row.get("compartment_id", -1)) != compartment_id:
			continue
		var label: Label = row.get("main_label", null) as Label
		if label == null or not is_instance_valid(label) or not label.visible:
			continue
		var rect: Rect2 = row.get("main_rect", Rect2()) as Rect2
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			rect = Rect2(label.position, label.size if label.size.x > 0.0 else label.get_minimum_size())
		result.append({
			"basin_key": str(key),
			"display_group_key": str(row.get("key", key)),
			"anchor_cell": row.get("anchor_cell", Vector2i(-1, -1)),
			"wet": bool(row.get("wet", false)),
			"floor_indices": (row.get("floor_indices", []) as Array).duplicate(),
			"generation": int(row.get("generation", _badge_generation)),
			"text": label.text,
			"position": label.position,
			"rect": rect,
			"basin_index": 0 if bool(row.get("wet", false)) else 1,
		})
	return result


## 全部角标行只读快照（自检用）。
func get_cabin_badge_rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key: Variant in _badge_rows.keys():
		var row: Dictionary = _badge_rows[key] as Dictionary
		var main_label: Label = row.get("main_label", null) as Label
		if main_label == null or not is_instance_valid(main_label) or not main_label.visible:
			continue
		result.append(row.duplicate())
	return result


## 水位 / 停电 / 水位标签 / 塞钱箱警示层 Z-index（自检用）。
func get_water_layer_z() -> int:
	return _water_layer.z_index if _water_layer != null else 0


func get_outage_layer_z() -> int:
	return _outage_layer.z_index if _outage_layer != null else 0


func get_water_label_layer_z() -> int:
	return _water_label_layer.z_index if _water_label_layer != null else 0


func get_breaker_layer_z() -> int:
	return _breaker_layer.z_index if _breaker_layer != null else 0


func get_interact_prompt_layer_z() -> int:
	return _interact_prompt_layer.z_index if _interact_prompt_layer != null else 0


func get_interact_prompt_text() -> String:
	if _interact_prompt_label == null or not is_instance_valid(_interact_prompt_label):
		return ""
	return _interact_prompt_label.text


func is_interact_prompt_visible() -> bool:
	return _interact_prompt_label != null and is_instance_valid(_interact_prompt_label) and _interact_prompt_label.visible


func get_interact_prompt_global_rect() -> Rect2:
	if _interact_prompt_label == null or not is_instance_valid(_interact_prompt_label):
		return Rect2()
	return _interact_prompt_label.get_global_rect()


func get_water_label_style(compartment_id: int) -> StyleBoxFlat:
	var label: Label = _water_labels.get(compartment_id, null) as Label
	if label == null or not is_instance_valid(label) or not label.visible:
		return null
	return label.get_theme_stylebox("normal") as StyleBoxFlat


func get_water_label_font_color(compartment_id: int) -> Color:
	var label: Label = _water_labels.get(compartment_id, null) as Label
	if label == null or not is_instance_valid(label) or not label.visible:
		return Color.WHITE
	return label.get_theme_color("font_color")


func get_water_trend_text(compartment_id: int) -> String:
	var trend_label: Label = _water_trend_labels.get(compartment_id, null) as Label
	if trend_label == null or not is_instance_valid(trend_label) or not trend_label.visible:
		return ""
	return trend_label.text


func get_water_trend_color(compartment_id: int) -> Color:
	var trend_label: Label = _water_trend_labels.get(compartment_id, null) as Label
	if trend_label == null or not is_instance_valid(trend_label) or not trend_label.visible:
		return Color.WHITE
	return trend_label.get_theme_color("font_color")


func get_breaker_buffer_text() -> String:
	if _breaker_buffer_label == null or not is_instance_valid(_breaker_buffer_label) or not _breaker_buffer_label.visible:
		return ""
	return _breaker_buffer_label.text


func is_breaker_buffer_visible() -> bool:
	if _breaker_buffer_label != null and is_instance_valid(_breaker_buffer_label) and _breaker_buffer_label.visible:
		return true
	for key: Variant in _badge_rows.keys():
		var row: Dictionary = _badge_rows[key] as Dictionary
		var buffer_label: Label = row.get("buffer_label", null) as Label
		if buffer_label != null and is_instance_valid(buffer_label) and buffer_label.visible:
			return true
	return false


## 某个分舱的水位百分比标签文本（自检与调试用）。
func get_water_label_text(compartment_id: int) -> String:
	var label: Label = _water_labels.get(compartment_id, null) as Label
	if label == null or not is_instance_valid(label) or not label.visible:
		return ""
	return label.text


## 塞钱箱警示框是否已挂上（自检与调试用）。
func has_breaker_alert_frame() -> bool:
	return not _breaker_frames.is_empty()


## 塞钱箱警示框内部实心填充的最大 alpha（纯空心描边应 <= 0.06）。
func get_breaker_alert_fill_alpha() -> float:
	var best: float = 0.0
	for frame: ColorRect in _breaker_frames:
		if is_instance_valid(frame):
			best = maxf(best, frame.color.a)
	return best


## 合闸进度条当前是否可见（归零时应同步隐藏）。
func is_breaker_progress_visible() -> bool:
	return _breaker_bar_bg != null and is_instance_valid(_breaker_bar_bg) and _breaker_bar_bg.visible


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
			"z_index": int(entry.get("z_index", Z_LAYER.FURNITURE)),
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
	if _is_renderable_exterior_window(cell):
		return ART_BROKEN_WINDOW_KEY if _art_broken_windows.has(cell) else ART_WINDOW_KEY
	match _grid.get_cell_type(cell):
		GridModel.CellType.FLOOR:
			return ART_DECK_FLOOR_KEY
		GridModel.CellType.LADDER:
			return _ladder_art_key(cell)
		GridModel.CellType.WINDOW:
			return ART_DECK_FLOOR_KEY
	return ""


## 这一格是否室外开放空天（VOID 或网格越界）。
func _is_exterior_open_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return true
	return _grid.get_cell_type(cell) == GridModel.CellType.VOID


func _has_inset_window(cell: Vector2i) -> bool:
	return _ops != null and _ops.has_inset_window(cell)


## 旧外围窗要求与空天相邻，内嵌窗由甲板外缘直接确定。
func _is_renderable_exterior_window(cell: Vector2i) -> bool:
	if _has_inset_window(cell):
		return true
	if _grid == null or _grid.get_cell_type(cell) != GridModel.CellType.WINDOW:
		return false
	return _is_exterior_open_cell(cell + Vector2i(-1, 0)) or _is_exterior_open_cell(cell + Vector2i(1, 0))


## 地板格贴图：船底最下行渲染龙骨（hull_keel），顶层且正上方（y - 1）为室外开放空间时渲染屋檐（deck_roof），
## 正上方已被新舱室或夹层结构覆盖时改为室内木板衔接（deck_floor）。龙骨优先于屋檐。
func _ladder_art_key(cell: Vector2i) -> String:
	if _art_ladder_layout.has(cell):
		return str((_art_ladder_layout[cell] as Dictionary)["key"])
	var has_above: bool = _is_ladder_cell(cell + Vector2i(0, -1))
	var has_below: bool = _is_ladder_cell(cell + Vector2i(0, 1))
	if has_above and has_below:
		return ART_LADDER_MID_KEY
	if has_below or not has_above:
		return ART_LADDER_TOP_KEY if _has_ladder_top_support(cell) else ART_LADDER_MID_KEY
	return ART_LADDER_BOTTOM_KEY


## 这一格是不是梯子格（越界按不是算）。
func _is_ladder_cell(cell: Vector2i) -> bool:
	if _grid == null or not _grid.is_in_bounds(cell):
		return false
	return _grid.is_ladder(cell)


## 某列梯子最顶格上方是否存在可出梯的楼板 / 平台 / 结构依托（决定用带钩 ladder_top 还是平顶收口）。
func _has_ladder_top_support(top_cell: Vector2i) -> bool:
	if _grid == null:
		return false
	var above: Vector2i = top_cell + Vector2i(0, -1)
	if not _grid.is_in_bounds(above):
		return false
	if _grid.is_platform(above):
		return true
	var above_type: int = _grid.get_cell_type(above)
	return above_type == GridModel.CellType.FLOOR \
		or above_type == GridModel.CellType.LADDER


## 这一格是否为供梯子收脚的实心落脚地板（其正下方不能再接梯子或挑高开口）。
func _is_ladder_landing_floor(cell: Vector2i) -> bool:
	return _grid.has_cabin(cell) and not _grid.open_floors.has(cell)


func _has_ladder_landing_below(cell: Vector2i) -> bool:
	if _grid == null:
		return false
	for probe_y: int in range(cell.y + 1, _grid.height):
		var probe: Vector2i = Vector2i(cell.x, probe_y)
		var probe_type: int = _grid.get_cell_type(probe)
		if probe_type == GridModel.CellType.LADDER or probe_type == GridModel.CellType.FLOOR:
			return true
		if probe_type != GridModel.CellType.VOID:
			return false
	return false


## 扫描每列的连续梯子段：每个 LADDER 头格最多向下投影 1 格脚段 (x, head_y + 1)；
## 绝不穿过 open_floors/VOID 向无实建梯子的下层投影；仅当 head_y + 2 也建有梯子时才自然合并。
func _compute_ladder_visual_layout() -> Dictionary:
	var layout: Dictionary = {}
	_art_ladder_runs.clear()
	if _grid == null:
		return layout
	for x: int in range(_grid.width):
		var runs: Array = []
		var current_run: Array[Vector2i] = []
		var in_run: bool = false
		var last_ladder_y: int = -999999
		for y: int in range(-_grid.top_extent, _grid.height):
			var pos: Vector2i = Vector2i(x, y)
			var is_ladder: bool = _is_ladder_cell(pos)
			if not in_run:
				if is_ladder:
					in_run = true
					current_run = [pos]
					last_ladder_y = y
				else:
					continue
			else:
				if is_ladder:
					current_run.append(pos)
					last_ladder_y = y
				elif y == last_ladder_y + 1:
					var cell_type: int = _grid.get_cell_type(pos)
					var is_valid_foot: bool = (cell_type == GridModel.CellType.FLOOR or _grid.open_floors.has(pos))
					if is_valid_foot:
						current_run.append(pos)
					else:
						runs.append(current_run)
						current_run = []
						in_run = false
						continue
				else:
					runs.append(current_run)
					current_run = []
					in_run = false
					continue

			# 仅在以下两种情况继续合并：下一格本身是梯子，或当前刚到 1 格脚段且再下一格建有梯子。
			var below: Vector2i = Vector2i(x, y + 1)
			var below_is_ladder: bool = _is_ladder_cell(below)
			if not is_ladder:
				# 当前已是 1 格脚段：仅当 head_y + 2 也建有梯子时继续合并。
				if not below_is_ladder:
					runs.append(current_run)
					current_run = []
					in_run = false
			elif not below_is_ladder:
				if not _grid.is_in_bounds(below):
					runs.append(current_run)
					current_run = []
					in_run = false
				else:
					var below_type: int = _grid.get_cell_type(below)
					var can_project_one_foot: bool = (below_type == GridModel.CellType.FLOOR or _grid.open_floors.has(below))
					if not can_project_one_foot:
						runs.append(current_run)
						current_run = []
						in_run = false

		if in_run and not current_run.is_empty():
			runs.append(current_run)

		for raw_run: Variant in runs:
			var run: Array[Vector2i] = raw_run as Array[Vector2i]
			var count: int = run.size()
			var run_flat_top: bool = false
			for idx: int in range(count):
				var cell: Vector2i = run[idx]
				var key: String = ART_LADDER_MID_KEY
				var flat_top: bool = false
				if idx == 0:
					if _has_ladder_top_support(cell):
						key = ART_LADDER_TOP_KEY
					else:
						key = ART_LADDER_MID_KEY
						flat_top = true
						run_flat_top = true
				elif idx == count - 1:
					key = ART_LADDER_BOTTOM_KEY
				layout[cell] = {
					"key": key,
					"flat_top": flat_top,
				}
			if count > 0:
				_art_ladder_runs.append({
					"column": x,
					"top": run[0],
					"bottom": run[count - 1],
					"flat_top": run_flat_top,
					"cells": run,
				})
	return layout


## F3 白盒模式下按合并后的整段通高矩形连续绘制梯子竖井（仅最顶层保留弯钩，中段/底段贯通）。
func _on_draw_whitebox_ladder_layer() -> void:
	if _whitebox_ladder_layer == null or _grid == null or not _art_whitebox:
		return
	var cs: float = float(_grid.cell_size)
	var rail_col: Color = Color(0.76, 0.54, 0.24, 0.94)
	var rung_col: Color = Color(0.86, 0.68, 0.36, 0.90)
	var rail_w: float = 4.0
	var rail_inset: float = cs * 0.22
	for raw_run: Variant in _art_ladder_runs:
		var run: Dictionary = raw_run as Dictionary
		var top_cell: Vector2i = run["top"] as Vector2i
		var bottom_cell: Vector2i = run["bottom"] as Vector2i
		var flat_top: bool = bool(run.get("flat_top", false))
		var left_x: float = float(top_cell.x) * cs + rail_inset
		var right_x: float = float(top_cell.x + 1) * cs - rail_inset - rail_w
		var y_top: float = float(top_cell.y) * cs + (4.0 if not flat_top else 1.0)
		var y_bot: float = float(bottom_cell.y + 1) * cs - 2.0
		var span_h: float = maxf(y_bot - y_top, 4.0)
		_whitebox_ladder_layer.draw_rect(Rect2(left_x, y_top, rail_w, span_h), rail_col, true)
		_whitebox_ladder_layer.draw_rect(Rect2(right_x, y_top, rail_w, span_h), rail_col, true)
		if not flat_top:
			_whitebox_ladder_layer.draw_rect(Rect2(left_x, y_top, 9.0, 3.0), rail_col, true)
			_whitebox_ladder_layer.draw_rect(Rect2(right_x, y_top, 9.0, 3.0), rail_col, true)
		var rung_x: float = left_x + rail_w
		var rung_w: float = maxf(right_x - rung_x, 2.0)
		var y_rung: float = y_top + 9.0
		while y_rung <= y_bot - 6.0:
			_whitebox_ladder_layer.draw_rect(Rect2(rung_x, y_rung, rung_w, 2.5), rung_col, true)
			y_rung += 14.0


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
func _is_pump_occupant(occupant: GridModel.Occupant) -> bool:
	return occupant != null and (occupant.block_type == FloodSystem.PUMP_BLOCK_ID or occupant.has_trait(FloodSystem.PUMP_TRAIT))


func _is_pump_redundant(occupant: GridModel.Occupant) -> bool:
	if _flood == null or not _is_pump_occupant(occupant):
		return false
	return _flood.is_pump_cell_redundant(occupant.origin)


func _block_art_key(block_id: StringName, redundant: bool = false) -> String:
	var states: Dictionary = state_art.get(block_id, {})
	if _power_tripped or redundant:
		return states.get("off", states.get("on", ""))
	return states.get("on", "")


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


## 计算当前相机（或无相机时视口）在世界坐标系下可见的矩形区域。
func _get_visible_world_rect() -> Rect2:
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Rect2()
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera2D = vp.get_camera_2d()
			if cam != null:
				if cam.has_method("get_visible_world_rect"):
					return cam.call("get_visible_world_rect", viewport_size)
				var z: float = maxf(cam.zoom.x, 0.01)
				var vis_size: Vector2 = viewport_size / z
				var center: Vector2 = cam.get_screen_center_position()
				return Rect2(center - vis_size * 0.5, vis_size)
	return Rect2(Vector2.ZERO, viewport_size)


## 背景铺满视口（兼容无相机直出与 Camera2D 缩放/平移下的全覆盖防露边）。
func _update_backdrop_fit() -> void:
	if _art_backdrop == null or _art_backdrop.texture == null:
		return
	var target_rect: Rect2 = _get_visible_world_rect()
	var texture_size: Vector2 = _art_backdrop.texture.get_size()
	if target_rect.size.x <= 0.0 or target_rect.size.y <= 0.0:
		return
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var has_camera: bool = is_inside_tree() and get_viewport() != null and get_viewport().get_camera_2d() != null
	if has_camera:
		target_rect = target_rect.grow(2.0)
	var factor: float = maxf(target_rect.size.x / texture_size.x, target_rect.size.y / texture_size.y)
	_art_backdrop.scale = Vector2(factor, factor)
	_art_backdrop.position = target_rect.position + (target_rect.size - texture_size * factor) * 0.5
	_sync_fullscreen_overlays(target_rect, has_camera)


## 当存在 Camera2D 时同步扩展白盒夜空背景与停电全屏遮罩，防止拉远或平移时露出灰底边缘。
func _sync_fullscreen_overlays(target_rect: Rect2, has_camera: bool) -> void:
	if not has_camera or _grid == null:
		return
	var full: Rect2i = _grid.get_full_bounds()
	var cs: float = float(_grid.cell_size)
	var full_rect: Rect2 = Rect2(
		Vector2(float(full.position.x) * cs, float(full.position.y) * cs),
		Vector2(float(full.size.x) * cs, float(full.size.y) * cs)
	)
	var cover_rect: Rect2 = full_rect.merge(target_rect)
	var local_pos: Vector2 = to_local(cover_rect.position)
	var local_end: Vector2 = to_local(cover_rect.end)
	var local_size: Vector2 = local_end - local_pos
	if _art_background_rect != null and is_instance_valid(_art_background_rect):
		_art_background_rect.position = local_pos
		_art_background_rect.size = local_size
	if _outage_rect != null and is_instance_valid(_outage_rect):
		_outage_rect.position = local_pos
		_outage_rect.size = local_size


## 立即刷新背景铺满矩形（供无头自检同步校验）。
func refresh_backdrop_fit() -> void:
	_update_backdrop_fit()


## 返回当前背景精灵在世界坐标系下覆盖的矩形（自检用）。
func get_backdrop_world_rect() -> Rect2:
	if _art_backdrop == null or not is_instance_valid(_art_backdrop) or _art_backdrop.texture == null:
		return Rect2()
	return Rect2(_art_backdrop.position, _art_backdrop.texture.get_size() * _art_backdrop.scale)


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
func _refresh_cell_art(cell: Vector2i, index: int, interior: bool = false) -> void:
	if _art_layer == null or _grid == null:
		return
	if _art_broken_windows.has(cell) and not _is_renderable_exterior_window(cell):
		_art_broken_windows.erase(cell)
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
			var flat_top: bool = false
			if _grid.get_cell_type(cell) == GridModel.CellType.LADDER and _art_ladder_layout.has(cell):
				flat_top = bool((_art_ladder_layout[cell] as Dictionary).get("flat_top", false))
			_place_cell_sprite(sprite, key, cell, flat_top)
			sprite.self_modulate = Color.WHITE
	else:
		if sprite != null and is_instance_valid(sprite):
			_art_cell_sprites.erase(cell)
			sprite.queue_free()
			sprite = null
	var art_shown: bool = sprite != null and is_instance_valid(sprite) and not _art_whitebox
	if sprite != null and is_instance_valid(sprite):
		sprite.visible = art_shown
	var need_cabin_wall: bool = _needs_cabin_wall_art(cell, interior)
	_refresh_cabin_wall_art(cell, need_cabin_wall)
	var cabin_wall_shown: bool = need_cabin_wall and _art_entries.has(ART_DECK_FLOOR_KEY) and not _art_whitebox
	# 纯黑夜空格在和纸背景开启时让位给背景贴图，露出海浪。
	var is_sea: bool = rect.color.is_equal_approx(COLOR_VOID)
	var hidden_by_art: bool = art_shown or cabin_wall_shown
	var hidden_by_sea: bool = _backdrop_active() and is_sea
	rect.visible = not (hidden_by_art or hidden_by_sea)
	var platform_art_shown: bool = _grid.is_platform(cell) and _art_entries.has(ART_PLATFORM_KEY) and not _art_whitebox
	label.visible = not art_shown and not platform_art_shown and _cell_tag(cell) != ""


## 只刷新一格的贴图（危机落地 / 结束时用）。
func _refresh_cell_art_at(cell: Vector2i) -> void:
	var index: int = _cell_positions.find(cell)
	if index < 0:
		return
	var interior: bool = _is_interior_cell(cell, _compute_row_hull_ranges())
	_refresh_cell_art(cell, index, interior)


## 舱内梯井与室内空格使用连续的木板背板。
func _needs_cabin_wall_art(cell: Vector2i, interior: bool) -> bool:
	if _grid == null:
		return false
	var cell_type: int = _grid.get_cell_type(cell)
	if cell_type == GridModel.CellType.LADDER:
		if interior:
			return true
		return _is_enclosed_cabin_ladder(cell)
	if cell_type == GridModel.CellType.VOID and interior:
		return true
	return false


## 梯子虽在船体最左/最右列（interior 为 false），但上下已被船体结构夹住或左右紧邻夹层结构时，仍属于舱内梯井。
func _is_enclosed_cabin_ladder(cell: Vector2i) -> bool:
	var has_below_hull: bool = _grid.is_in_bounds(cell + Vector2i(0, 1)) and _is_hull_type(_grid.get_cell_type(cell + Vector2i(0, 1)))
	if not has_below_hull:
		return false
	var above: Vector2i = cell + Vector2i(0, -1)
	if _grid.is_in_bounds(above):
		var above_type: int = _grid.get_cell_type(above)
		if _is_hull_type(above_type) and above_type != GridModel.CellType.LADDER:
			return true
		# 上格也是梯子时，只要左右任一侧紧邻实心船体结构（如 2 格高梯井旁紧邻上层甲板），仍属舱内梯井。
		if above_type == GridModel.CellType.LADDER and _has_side_hull_neighbor(cell):
			return true
	return false


func _has_side_hull_neighbor(cell: Vector2i) -> bool:
	for dx: int in [-1, 1]:
		var side: Vector2i = cell + Vector2i(dx, 0)
		if _grid.is_in_bounds(side) and _is_hull_type(_grid.get_cell_type(side)):
			return true
	return false


func _refresh_cabin_wall_art(cell: Vector2i, need_wall: bool) -> void:
	if _art_layer == null:
		return
	var should_build: bool = need_wall and _art_entries.has(ART_DECK_FLOOR_KEY)
	var wall_sprite: Sprite2D = _art_cabin_sprites.get(cell, null) as Sprite2D
	if should_build:
		if wall_sprite == null or not is_instance_valid(wall_sprite):
			wall_sprite = _make_art_sprite(ART_DECK_FLOOR_KEY)
			if wall_sprite != null:
				wall_sprite.name = "Art_cabin_wall"
				_art_layer.add_child(wall_sprite)
				_art_cabin_sprites[cell] = wall_sprite
		if wall_sprite != null and is_instance_valid(wall_sprite):
			_place_cell_sprite(wall_sprite, ART_DECK_FLOOR_KEY, cell)
			wall_sprite.z_index = ART_CABIN_WALL_Z
			wall_sprite.self_modulate = Color.WHITE
			wall_sprite.visible = not _art_whitebox
	elif wall_sprite != null and is_instance_valid(wall_sprite):
		_art_cabin_sprites.erase(cell)
		wall_sprite.queue_free()


## 平台层刷新后同步校验所有平台格的 "台" 字短标签：美术模式且平台贴图可用时强制隐藏。
func _refresh_platform_labels() -> void:
	if _grid == null:
		return
	var platform_art_shown: bool = _art_entries.has(ART_PLATFORM_KEY) and not _art_whitebox
	for index: int in range(_cell_positions.size()):
		var cell: Vector2i = _cell_positions[index]
		if not _grid.is_platform(cell):
			continue
		var label: Label = _cell_labels[index]
		if platform_art_shown:
			label.visible = false
		else:
			label.visible = _cell_tag(cell) != ""


## 把结构贴图按清单对齐到格子（底边中心贴甲板上表面；flat_top 为 true 时裁去 ladder_mid 顶部凸出端）。
func _place_cell_sprite(sprite: Sprite2D, key: String, cell: Vector2i, flat_top: bool = false) -> void:
	var entry: Dictionary = _art_entries[key]
	var span: Vector2i = entry["span"]
	var anchor: String = entry["anchor"]
	var rect: Rect2 = _cell_footprint(cell, span)
	sprite.name = "Art_" + key
	_place_art_sprite(sprite, key, _rect_anchor_point(anchor, rect))
	sprite.z_index = Z_LAYER.STRUCTURE_BACK if key in [ART_LADDER_TOP_KEY, ART_LADDER_MID_KEY, ART_LADDER_BOTTOM_KEY, ART_PLATFORM_KEY] else Z_LAYER.CABIN_WALL
	if flat_top and sprite.texture != null:
		var base_rect: Rect2 = entry["region_rect"] as Rect2 if entry.has("region_rect") else Rect2(Vector2.ZERO, sprite.texture.get_size())
		var trim: float = minf(ART_LADDER_FLAT_TOP_TRIM_PX, base_rect.size.y * 0.25)
		sprite.region_enabled = true
		sprite.region_rect = Rect2(base_rect.position.x, base_rect.position.y + trim, base_rect.size.x, base_rect.size.y - trim)
		var clipped_size: Vector2 = Vector2(base_rect.size.x, base_rect.size.y - trim) * sprite.scale
		sprite.position = _rect_anchor_point(anchor, rect) - _anchor_offset(anchor, clipped_size)
	elif entry.has("region_rect"):
		var r: Rect2 = entry["region_rect"] as Rect2
		sprite.region_enabled = true
		sprite.region_rect = r
		var clipped_size: Vector2 = r.size * sprite.scale
		sprite.position = _rect_anchor_point(anchor, rect) - _anchor_offset(anchor, clipped_size)
	else:
		sprite.region_enabled = false


## 梯子与舱内木墙分开绘制。
func _refresh_projected_ladder_art() -> void:
	if _art_layer == null or _grid == null:
		return
	var wanted: Dictionary = {}
	for raw_cell: Variant in _art_ladder_layout.keys():
		var cell: Vector2i = raw_cell as Vector2i
		if _grid.get_cell_type(cell) == GridModel.CellType.LADDER:
			continue
		var info: Dictionary = _art_ladder_layout[cell]
		var key: String = str(info["key"])
		if not _art_entries.has(key):
			continue
		wanted[cell] = true
		var sprite: Sprite2D = _art_ladder_sprites.get(cell, null) as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			sprite = _make_art_sprite(key)
			if sprite != null:
				_art_layer.add_child(sprite)
				_art_ladder_sprites[cell] = sprite
		if sprite != null and is_instance_valid(sprite):
			_place_cell_sprite(sprite, key, cell, bool(info.get("flat_top", false)))
			sprite.visible = not _art_whitebox
	for key_cell: Variant in _art_ladder_sprites.keys():
		if wanted.has(key_cell):
			continue
		var stale: Sprite2D = _art_ladder_sprites[key_cell]
		_art_ladder_sprites.erase(key_cell)
		if is_instance_valid(stale):
			stale.queue_free()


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
				# 木板顶面贴层内 H 边，支架落在边线下方。
				var entry: Dictionary = _art_entries[ART_PLATFORM_KEY]
				var anchor: String = entry["anchor"]
				_place_art_sprite(sprite, ART_PLATFORM_KEY, _rect_anchor_point(anchor, _cell_footprint(cell, Vector2i.ONE)))
				sprite.position.y += _grid.cell_size * 0.26
				sprite.z_index = Z_LAYER.STRUCTURE_BACK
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


## 刷新所有方块的贴图 / 白盒显隐：贴图键随供电与冗余待机状态切换（抽水泵通电 / 断电两态）。
func _refresh_block_art() -> void:
	if _art_layer == null or _grid == null:
		return
	for key: Variant in _visuals.keys():
		var visual: BlockVisual = _visuals[key]
		if not is_instance_valid(visual):
			continue
		var occupant: GridModel.Occupant = _grid.get_occupant(int(key))
		var redundant: bool = _is_pump_redundant(occupant)
		if _is_pump_occupant(occupant):
			visual.set_powered(not _power_tripped and not redundant)
		var art_key: String = _block_art_key(visual.block_id, redundant)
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
				if occupant != null:
					_place_block_sprite(sprite, art_key, occupant)
				sprite.visible = not _art_whitebox
		else:
			if sprite != null and is_instance_valid(sprite):
				_art_block_sprites.erase(key)
				sprite.queue_free()
				sprite = null
		_set_whitebox_visible(visual, not (has_art and not _art_whitebox))
	_apply_night_mix()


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
	# 地板家具本体统一压在 FURNITURE 层(10)，保证与家具共格的破洞叠加贴图(LEAK_DECAL 14)始终在其上方。
	var definition: BlockDefinition = _grid.block_rules.get(occupant.block_type)
	sprite.z_index = Z_LAYER.facility(definition) if definition != null else Z_LAYER.FURNITURE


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
	if _flood != null:
		refresh_water()


## 危机结束：破洞贴图撤掉，破损舷窗复原。
func _on_hazard_resolved(kind: StringName, cell: Vector2i, _outcome: StringName) -> void:
	match kind:
		&"leak":
			_remove_leak_overlay(cell)
		&"window_threat":
			_art_broken_windows.erase(cell)
			_refresh_cell_art_at(cell)
	if _flood != null:
		refresh_water()


## 昼夜阶段切换：一旦离开黑夜（进入结算或白昼），立即清空残留破窗与漏水表现，绝不在白昼留假破窗。
func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	_current_phase = new_phase
	_phase_synced = true
	if new_phase != GameCycle.Phase.NIGHT:
		_clear_all_hazard_art()
		_power_flash_timer = 0.0
	_refresh_atmosphere()


## 供测试手动同步昼夜阶段并刷新光影氛围。
func set_phase(phase: int) -> void:
	_current_phase = phase
	_phase_synced = true
	if phase != GameCycle.Phase.NIGHT:
		_power_flash_timer = 0.0
	_refresh_atmosphere()


## 强制清空所有动态危机贴图并复原舷窗外观。
func _clear_all_hazard_art() -> void:
	if not _art_broken_windows.is_empty():
		var broken_cells: Array = _art_broken_windows.keys()
		_art_broken_windows.clear()
		for value: Variant in broken_cells:
			_refresh_cell_art_at(value as Vector2i)
	if not _art_leak_sprites.is_empty():
		var leak_cells: Array = _art_leak_sprites.keys()
		for value: Variant in leak_cells:
			_remove_leak_overlay(value as Vector2i)


## 破洞漏水的叠加贴图（Z = LEAK_DECAL 14，高于地板家具本体 FURNITURE 10 与 2x1 画框叠层 11，
## 低于主角 CREW 15 与积水 COMPARTMENT_WATER 18）：与家具共格时也不会被画框/水泵遮挡，危机结束即撤掉。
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
	# 即使未来家具贴图自带更高 z_index，破洞叠加也至少压在 FURNITURE 层之上。
	sprite.z_index = maxi(ART_LEAK_HOLE_Z, Z_LAYER.FURNITURE + 1)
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
		# 通用视觉缩放倍率（含船长卡 visual_scale）：仍以脚底中心 pivot 为锚点，缩放不浮空。
		var scale_factor: float = player.get_visual_scale_factor()
		if not is_equal_approx(scale_factor, 1.0) and _art_entries.has(key):
			var entry: Dictionary = _art_entries[key]
			_art_player_sprite.scale = (entry["scale"] as Vector2) * scale_factor
			var scaled_size: Vector2 = (entry["texture"] as Texture2D).get_size() * _art_player_sprite.scale
			_art_player_sprite.position = pivot - _anchor_offset(str(entry["anchor"]), scaled_size)
		_art_player_sprite.z_index = Z_LAYER.CREW
	var art_shown: bool = art_available and not _art_whitebox
	_art_player_sprite.visible = art_shown
	# 向左移动时水平翻转立绘（锚点不变，只镜像贴图本身）。
	_art_player_sprite.flip_h = _art_player_facing_left
	if _art_player_body != null:
		_art_player_body.visible = not art_shown
	if _art_player_tag != null:
		_art_player_tag.visible = not art_shown


## 主角当前该用哪张立绘：舀水 > 挥槌（含停电期间修复/合闸）> 停电惊慌 > 奔跑 > 待机。
func _player_pose_key(player: Player) -> String:
	if player.is_bailing():
		return ART_PLAYER_BAIL
	if Time.get_ticks_msec() < _art_player_repair_until:
		return ART_PLAYER_HAMMER
	if _power_tripped:
		return ART_PLAYER_PANIC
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
	_update_readability_visibility()
	_update_player_art()
	_sync_crew_whitebox()
	_refresh_atmosphere()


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
	for key: Variant in _art_cabin_sprites.keys():
		if is_instance_valid(_art_cabin_sprites[key]):
			total += 1
	for key: Variant in _art_ladder_sprites.keys():
		if is_instance_valid(_art_ladder_sprites[key]):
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
	if sprite != null and is_instance_valid(sprite):
		return true
	var platform_sprite: Sprite2D = _art_platform_sprites.get(cell, null) as Sprite2D
	return platform_sprite != null and is_instance_valid(platform_sprite)


## 某一格是否存在高架平台贴图精灵（自检与调试用）。
func has_platform_art(cell: Vector2i) -> bool:
	var sprite: Sprite2D = _art_platform_sprites.get(cell, null) as Sprite2D
	return sprite != null and is_instance_valid(sprite)


## 某一格是否已铺设舱内 Z=0 障子内壁背景精灵（自检与调试用）。
func has_cabin_wall_art(cell: Vector2i) -> bool:
	var sprite: Sprite2D = _art_cabin_sprites.get(cell, null) as Sprite2D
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


## 指定占格实例当前使用的贴图键（含单分舱抽水泵超限待机降级，自检用）。
func get_occupant_art_key(occupant_id: int) -> String:
	if _grid == null:
		return ""
	var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
	if occupant == null:
		return ""
	return _block_art_key(occupant.block_type, _is_pump_redundant(occupant))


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


## 某一格在梯子跨格投影中使用的贴图键（涵盖原生 LADDER 格与向下投影格，自检用）。
func get_ladder_visual_key(cell: Vector2i) -> String:
	if not _art_ladder_layout.has(cell):
		return ""
	return str((_art_ladder_layout[cell] as Dictionary).get("key", ""))


## 某一格是否存在跨格投影生成的梯子叠加精灵（自检用）。
func has_projected_ladder_art(cell: Vector2i) -> bool:
	var sprite: Sprite2D = _art_ladder_sprites.get(cell, null) as Sprite2D
	return sprite != null and is_instance_valid(sprite)


## 某一格的梯子顶格是否启用了空天平顶收口（自检用）。
func is_ladder_flat_top(cell: Vector2i) -> bool:
	if not _art_ladder_layout.has(cell):
		return false
	return bool((_art_ladder_layout[cell] as Dictionary).get("flat_top", false))


## 当前合并后的纵向梯井段列表（自检用）。
func get_merged_ladder_runs() -> Array:
	return _art_ladder_runs.duplicate(true)


## 白盒舱内格线层当前是否可见（美术模式下应隐藏，F3 白盒模式下显示；自检用）。
func is_frame_layer_visible() -> bool:
	return _frame_layer != null and is_instance_valid(_frame_layer) and _frame_layer.visible


## 某一格结构精灵的 self_modulate（自检用）。
func get_cell_art_modulate(cell: Vector2i) -> Color:
	var sprite: Sprite2D = _art_cell_sprites.get(cell, null) as Sprite2D
	if sprite == null or not is_instance_valid(sprite):
		return Color.WHITE
	return sprite.self_modulate


## 某一格 Z=0 障子内壁背板精灵的 self_modulate（自检用）。
func get_cabin_wall_modulate(cell: Vector2i) -> Color:
	var sprite: Sprite2D = _art_cabin_sprites.get(cell, null) as Sprite2D
	if sprite == null or not is_instance_valid(sprite):
		return Color.WHITE
	return sprite.self_modulate


# ============================================================
# Step 2b-2：通行结构视觉辨识强化（纯程序化绘制，不动原有贴图画风）
# ============================================================

## 初始化三层程序化木构强化节点（全在 _art_layer 下，随 F3 白盒模式同步显隐）。
func _setup_readability_layers() -> void:
	if _art_layer == null:
		return
	_art_seam_layer = Node2D.new()
	_art_seam_layer.name = "ArtSeamSoftenerLayer"
	_art_seam_layer.z_index = ART_SEAM_SOFTENER_Z
	_art_seam_layer.draw.connect(_on_draw_seam_layer)
	_art_layer.add_child(_art_seam_layer)

	_art_beam_layer = Node2D.new()
	_art_beam_layer.name = "ArtFloorBeamLayer"
	_art_beam_layer.z_index = ART_FLOOR_BEAM_Z
	_art_beam_layer.draw.connect(_on_draw_beam_layer)
	_art_layer.add_child(_art_beam_layer)

	_art_platform_beam_layer = Node2D.new()
	_art_platform_beam_layer.name = "ArtPlatformBeamLayer"
	_art_platform_beam_layer.z_index = ART_PLATFORM_BEAM_Z
	_art_platform_beam_layer.draw.connect(_on_draw_platform_beam_layer)
	_art_layer.add_child(_art_platform_beam_layer)

	_art_pillar_layer = Node2D.new()
	_art_pillar_layer.name = "ArtWallPillarLayer"
	_art_pillar_layer.z_index = ART_WALL_PILLAR_Z
	_art_pillar_layer.draw.connect(_on_draw_pillar_layer)
	_art_layer.add_child(_art_pillar_layer)

	_art_window_back_layer = Node2D.new()
	_art_window_back_layer.name = "ArtWindowBackLayer"
	_art_window_back_layer.z_index = ART_WINDOW_BACK_Z
	_art_window_back_layer.draw.connect(_on_draw_window_back_layer)
	_art_layer.add_child(_art_window_back_layer)
	_update_readability_visibility()


func _update_readability_visibility() -> void:
	var shown: bool = not _art_whitebox and not _art_entries.is_empty()
	for layer: Node2D in [_art_seam_layer, _art_beam_layer, _art_platform_beam_layer, _art_pillar_layer, _art_window_back_layer]:
		if layer != null and is_instance_valid(layer):
			layer.visible = shown


## 重算并重绘：真实可站地板横梁 / 室内挑高柔化接缝 / 实心外墙与隔墙厚木立柱。
func _refresh_readability_overlays() -> void:
	_art_seam_rects.clear()
	_art_seam_cells.clear()
	_art_floor_beam_entries.clear()
	_art_floor_beam_cells.clear()
	_art_platform_beam_entries.clear()
	_art_platform_beam_cells.clear()
	_art_wall_pillar_entries.clear()
	_art_wall_pillar_cells.clear()
	_art_window_back_entries.clear()
	_art_window_back_cells.clear()

	if _grid == null:
		return

	var cell_size: float = float(_grid.cell_size)
	var use_window_back: bool = _current_hull_tier_id != HullTierSystem.FALLBACK_TIER_ID and not _current_hull_tier_id.is_empty()
	for y: int in range(-_grid.top_extent, _grid.height):
		for x: int in range(_grid.width):
			var cell: Vector2i = Vector2i(x, y)
			var cell_type: int = _grid.get_cell_type(cell)
			if use_window_back and _is_renderable_exterior_window(cell):
				var is_outboard_1f: bool = cell_type == GridModel.CellType.WINDOW and not _has_inset_window(cell)
				var win_rect: Rect2 = Rect2(float(x) * cell_size, float(y) * cell_size, cell_size, cell_size)
				var back_entry: Dictionary = {
					"cell": cell,
					"rect": win_rect,
					"outboard": is_outboard_1f,
				}
				_art_window_back_entries.append(back_entry)
				_art_window_back_cells[cell] = back_entry

			# 1. 弱化非楼板的室内垂直贯通暗缝（消除"假二层"错觉）。
			if _should_soften_bottom_seam(cell):
				var seam_rect: Rect2 = Rect2(
					float(x) * cell_size + 2.0,
					float(y + 1) * cell_size - 5.0,
					cell_size - 4.0,
					10.0
				)
				_art_seam_rects.append(seam_rect)
				_art_seam_cells[cell] = seam_rect

			# 2. 强化真实可站地板底缘承重横梁与高架平台踏面横梁。
			if _is_walkable_floor_beam_cell(cell):
				var beam_rect: Rect2 = Rect2(
					float(x) * cell_size,
					float(y + 1) * cell_size - ART_FLOOR_BEAM_HEIGHT - 1.0,
					cell_size,
					ART_FLOOR_BEAM_HEIGHT
				)
				var below_cell: Vector2i = cell + Vector2i(0, 1)
				var ladder_gap: bool = _is_ladder_cell(below_cell) \
					or (_art_ladder_layout.has(cell) and _art_ladder_layout.has(below_cell))
				var entry: Dictionary = {
					"cell": cell,
					"rect": beam_rect,
					"ladder_gap": ladder_gap,
				}
				_art_floor_beam_entries.append(entry)
				_art_floor_beam_cells[cell] = entry

			if _grid.is_platform(cell):
				var plat_rect: Rect2 = Rect2(
					float(x) * cell_size + 2.0,
					float(y + 1) * cell_size,
					cell_size - 4.0,
					5.0
				)
				_art_platform_beam_entries.append(plat_rect)
				_art_platform_beam_cells[cell] = plat_rect

			# 外缘只用竖向木梁收口，包含内嵌窗所在的实体格。
			if _is_hull_type(cell_type):
				if _is_exterior_boundary_neighbor(cell, cell + Vector2i(-1, 0)):
					var ext_left: Rect2 = Rect2(
						float(x) * cell_size,
						float(y) * cell_size,
						ART_WALL_PILLAR_WIDTH,
						cell_size
					)
					_record_wall_pillar(cell, "exterior_left", ext_left)
				if _is_exterior_boundary_neighbor(cell, cell + Vector2i(1, 0)):
					var ext_right: Rect2 = Rect2(
						float(x + 1) * cell_size - ART_WALL_PILLAR_WIDTH,
						float(y) * cell_size,
						ART_WALL_PILLAR_WIDTH,
						cell_size
					)
					_record_wall_pillar(cell, "exterior_right", ext_right)

	_update_readability_visibility()
	for layer: Node2D in [_art_seam_layer, _art_beam_layer, _art_platform_beam_layer, _art_pillar_layer, _art_window_back_layer]:
		if layer != null and is_instance_valid(layer):
			layer.queue_redraw()


func _record_wall_pillar(cell: Vector2i, kind: String, rect: Rect2) -> void:
	_art_wall_pillar_entries.append({
		"cell": cell,
		"kind": kind,
		"rect": rect,
	})
	var kinds: Array = _art_wall_pillar_cells.get(cell, [])
	if not kinds.has(kind):
		kinds.append(kind)
	_art_wall_pillar_cells[cell] = kinds


func _is_walkable_floor_beam_cell(cell: Vector2i) -> bool:
	return _grid.has_cabin(cell) and not _grid.open_floors.has(cell)


func _should_soften_bottom_seam(cell: Vector2i) -> bool:
	var below: Vector2i = cell + Vector2i(0, 1)
	if not _grid.is_in_bounds(below):
		return false
	if _grid.is_platform(cell) or _grid.is_platform(below):
		return false
	var cell_type: int = _grid.get_cell_type(cell)
	var below_type: int = _grid.get_cell_type(below)
	if cell_type == GridModel.CellType.FLOOR and below_type == GridModel.CellType.FLOOR:
		return _grid.deck_index(cell.y) == _grid.deck_index(below.y) or _grid.open_floors.has(cell)
	return false


func _is_exterior_boundary_neighbor(cell: Vector2i, neighbor: Vector2i) -> bool:
	if not _grid.is_in_bounds(neighbor):
		return true
	if _ops != null and _ops.is_built_column_at(cell):
		return not _ops.is_built_column_at(neighbor)
	var n_type: int = _grid.get_cell_type(neighbor)
	return n_type == GridModel.CellType.VOID or n_type == GridModel.CellType.WINDOW


func _on_draw_seam_layer() -> void:
	if _art_seam_layer == null:
		return
	for rect: Rect2 in _art_seam_rects:
		_art_seam_layer.draw_rect(rect, ART_SEAM_VEIL_COLOR, true)


func _on_draw_beam_layer() -> void:
	if _art_beam_layer == null:
		return
	var use_tier_beam: bool = _current_hull_tier_id != HullTierSystem.FALLBACK_TIER_ID and _tier_beam_texture != null
	for entry: Dictionary in _art_floor_beam_entries:
		var rect: Rect2 = entry["rect"]
		var ladder_gap: bool = bool(entry.get("ladder_gap", false))
		if not ladder_gap:
			if use_tier_beam:
				_art_beam_layer.draw_texture_rect(_tier_beam_texture, rect.grow_individual(0.0, 2.0, 0.0, 2.5), false)
			else:
				_draw_timber_beam(_art_beam_layer, rect, ART_BEAM_FILL_COLOR, ART_BEAM_HIGHLIGHT_COLOR)
		else:
			var side_w: float = minf(rect.size.x * 0.18, 12.0)
			var left_rect: Rect2 = Rect2(rect.position, Vector2(side_w, rect.size.y))
			var right_rect: Rect2 = Rect2(Vector2(rect.end.x - side_w, rect.position.y), Vector2(side_w, rect.size.y))
			if use_tier_beam:
				_art_beam_layer.draw_texture_rect(_tier_beam_texture, left_rect.grow_individual(0.0, 2.0, 0.0, 2.5), false)
				_art_beam_layer.draw_texture_rect(_tier_beam_texture, right_rect.grow_individual(0.0, 2.0, 0.0, 2.5), false)
			else:
				_draw_timber_beam(_art_beam_layer, left_rect, ART_BEAM_FILL_COLOR, ART_BEAM_HIGHLIGHT_COLOR)
				_draw_timber_beam(_art_beam_layer, right_rect, ART_BEAM_FILL_COLOR, ART_BEAM_HIGHLIGHT_COLOR)


func _on_draw_platform_beam_layer() -> void:
	if _art_platform_beam_layer == null:
		return
	for rect: Rect2 in _art_platform_beam_entries:
		_draw_timber_beam(_art_platform_beam_layer, rect, ART_PLATFORM_BEAM_FILL, ART_PLATFORM_BEAM_HIGHLIGHT)


func _draw_timber_beam(layer: Node2D, rect: Rect2, fill_color: Color, highlight_color: Color) -> void:
	var highlight_rect: Rect2 = Rect2(rect.position.x, rect.position.y - 2.0, rect.size.x, 2.0)
	var shadow_top: Rect2 = Rect2(rect.position.x, rect.end.y, rect.size.x, 3.0)
	var shadow_bottom: Rect2 = Rect2(rect.position.x, rect.end.y + 3.0, rect.size.x, 3.0)
	layer.draw_rect(shadow_bottom, ART_BEAM_SHADOW_BOTTOM_COLOR, true)
	layer.draw_rect(shadow_top, ART_BEAM_SHADOW_TOP_COLOR, true)
	layer.draw_rect(rect, fill_color, true)
	layer.draw_rect(highlight_rect, highlight_color, true)


func _on_draw_pillar_layer() -> void:
	if _art_pillar_layer == null:
		return
	for entry: Dictionary in _art_wall_pillar_entries:
		var rect: Rect2 = entry["rect"]
		var kind: String = str(entry["kind"])
		_art_pillar_layer.draw_rect(rect, ART_PILLAR_INK_COLOR, true)
		var core: Rect2 = Rect2(rect.position.x + 1.0, rect.position.y, maxf(rect.size.x - 2.0, 1.0), rect.size.y)
		_art_pillar_layer.draw_rect(core, ART_PILLAR_WOOD_COLOR, true)
		var highlight_x: float = core.end.x - 2.0 if kind == "exterior_left" else core.position.x
		var highlight_rect: Rect2 = Rect2(highlight_x, core.position.y, 1.5, core.size.y)
		_art_pillar_layer.draw_rect(highlight_rect, ART_PILLAR_HIGHLIGHT_COLOR, true)

	if _grid != null:
		var cell_size: float = float(_grid.cell_size)
		for flat_cell: Vector2i in _art_ladder_flat_top_cells:
			var cap_rect: Rect2 = Rect2(
				float(flat_cell.x) * cell_size + 12.0,
				float(flat_cell.y) * cell_size + 1.5,
				cell_size - 24.0,
				3.5
			)
			_art_pillar_layer.draw_rect(cap_rect, ART_PILLAR_INK_COLOR, true)
			_art_pillar_layer.draw_rect(
				Rect2(cap_rect.position.x + 1.0, cap_rect.position.y + 0.5, cap_rect.size.x - 2.0, 1.5),
				ART_BEAM_HIGHLIGHT_COLOR,
				true
			)


## 某一格是否绘制了真实可站地板承重横梁（自检用）。
func has_floor_beam_at(cell: Vector2i) -> bool:
	return _art_floor_beam_cells.has(cell)


## 某一格是否绘制了高架平台踏面横梁（自检用）。
func has_platform_beam_at(cell: Vector2i) -> bool:
	return _art_platform_beam_cells.has(cell)


# —— 船体三世代视觉演进（26a）——

func get_hull_tier_system() -> HullTierSystem:
	return hull_tiers


func get_hull_tier_id() -> String:
	return _current_hull_tier_id


func get_hull_tier_name() -> String:
	return _current_hull_tier_name


func get_hull_tier_texture_for_key(key: String) -> Texture2D:
	if _art_entries.has(key):
		return (_art_entries[key] as Dictionary).get("texture", null) as Texture2D
	return null


func bind_hull_tier_listener(listener: Node) -> void:
	if listener == null or not is_instance_valid(listener):
		return
	if not _hull_tier_listeners.has(listener):
		_hull_tier_listeners.append(listener)
	if not _current_hull_tier_id.is_empty() and listener.has_method("apply_hull_tier"):
		listener.call("apply_hull_tier", _current_hull_tier_id, hull_tiers)


func set_hull_tier_override(tier_id: String) -> void:
	hull_tiers.set_debug_override(tier_id)
	_apply_hull_tier_internal(false, true)
	refresh_cells()
	_refresh_leak_overlays_tier()


func refresh_hull_tier(allow_upgrade_notice: bool = false, force_apply: bool = false) -> bool:
	var changed: bool = _apply_hull_tier_internal(allow_upgrade_notice, force_apply)
	if changed or force_apply:
		refresh_cells()
		_refresh_leak_overlays_tier()
	return changed


func get_window_scale_factor(tier_id: String = "") -> float:
	var target: String = tier_id if not tier_id.is_empty() else _current_hull_tier_id
	match target:
		"t1_raft":
			return ART_WINDOW_SCALE_T1
		"t3_ironclad":
			return ART_WINDOW_SCALE_T3
		_:
			return 1.0


func has_window_backing_at(cell: Vector2i) -> bool:
	return _art_window_back_cells.has(cell)


func get_window_backing_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for key: Variant in _art_window_back_cells.keys():
		result.append(key as Vector2i)
	return result


func _on_draw_window_back_layer() -> void:
	if _art_window_back_layer == null or _art_window_back_entries.is_empty():
		return
	if _current_hull_tier_id == HullTierSystem.FALLBACK_TIER_ID:
		return
	var wall_entry: Dictionary = _art_entries.get(ART_DECK_FLOOR_KEY, {}) as Dictionary
	var wall_tex: Texture2D = wall_entry.get("texture", null) as Texture2D
	var wall_region: Rect2 = wall_entry.get("region_rect", Rect2()) as Rect2
	var has_region: bool = wall_entry.has("region_rect") and wall_region.size.x > 0.0 and wall_region.size.y > 0.0
	for entry: Dictionary in _art_window_back_entries:
		var rect: Rect2 = entry["rect"] as Rect2
		var outboard: bool = bool(entry.get("outboard", false))
		# 1) 铺满当前世代背墙底板（裁去边缘噪点，严丝合缝）。
		if wall_tex != null:
			if has_region:
				_art_window_back_layer.draw_texture_rect_region(wall_tex, rect, wall_region)
			else:
				_art_window_back_layer.draw_texture_rect(wall_tex, rect, false)
		# 2) 1F 船头/船尾外凸侧窗补齐对应世代简洁外框。
		if outboard:
			if _current_hull_tier_id == "t1_raft":
				var outer_col := Color("#2B1D14")
				var wood_col := Color("#6D543C")
				var hi_col := Color("#997A58")
				_art_window_back_layer.draw_rect(rect.grow(-0.5), outer_col, false, 3.0)
				_art_window_back_layer.draw_rect(rect.grow(-2.5), wood_col, false, 2.0)
				_art_window_back_layer.draw_rect(rect.grow(-3.8), hi_col, false, 0.8)
				for corner: Vector2 in [
					Vector2(rect.position.x + 5.0, rect.position.y + 5.0),
					Vector2(rect.end.x - 5.0, rect.position.y + 5.0),
					Vector2(rect.position.x + 5.0, rect.end.y - 5.0),
					Vector2(rect.end.x - 5.0, rect.end.y - 5.0),
				]:
					_art_window_back_layer.draw_circle(corner, 2.0, outer_col)
					_art_window_back_layer.draw_circle(corner, 1.0, hi_col)
			elif _current_hull_tier_id == "t3_ironclad":
				var ink_col := Color("#1A1D21")
				var iron_col := Color("#3F454C")
				var rivet_col := Color("#7C848E")
				_art_window_back_layer.draw_rect(rect.grow(-0.5), ink_col, false, 3.2)
				_art_window_back_layer.draw_rect(rect.grow(-2.5), iron_col, false, 2.2)
				_art_window_back_layer.draw_rect(rect.grow(-4.0), Color(0.486, 0.518, 0.557, 0.55), false, 0.9)
				for corner: Vector2 in [
					Vector2(rect.position.x + 5.0, rect.position.y + 5.0),
					Vector2(rect.end.x - 5.0, rect.position.y + 5.0),
					Vector2(rect.position.x + 5.0, rect.end.y - 5.0),
					Vector2(rect.end.x - 5.0, rect.end.y - 5.0),
				]:
					_art_window_back_layer.draw_circle(corner, 2.2, ink_col)
					_art_window_back_layer.draw_circle(corner, 1.1, rivet_col)


func _backup_default_hull_art_entries() -> void:
	_default_hull_art_entries.clear()
	for key: String in [
		ART_DECK_FLOOR_KEY,
		ART_LADDER_TOP_KEY,
		ART_LADDER_MID_KEY,
		ART_LADDER_BOTTOM_KEY,
		ART_WINDOW_KEY,
		ART_BROKEN_WINDOW_KEY,
		ART_LEAK_HOLE_KEY,
	]:
		if _art_entries.has(key):
			_default_hull_art_entries[key] = (_art_entries[key] as Dictionary).duplicate(true)


func _apply_hull_tier_internal(allow_upgrade_notice: bool, force_apply: bool = false) -> bool:
	var info: Dictionary = hull_tiers.evaluate_tier(_grid)
	if info.is_empty():
		return false
	var new_id: String = str(info.get("id", HullTierSystem.FALLBACK_TIER_ID))
	var new_index: int = int(info.get("tier_index", 2))
	var new_name: String = str(info.get("name", new_id))
	var is_override: bool = bool(info.get("is_override", false))
	var changed: bool = new_id != _current_hull_tier_id
	if not changed and not force_apply:
		return false
	var old_id: String = _current_hull_tier_id
	var old_index: int = _current_hull_tier_index
	_current_hull_tier_id = new_id
	_current_hull_tier_index = new_index
	_current_hull_tier_name = new_name

	# 1) 恢复 T2 默认或应用 T1/T3 槽位贴图。
	if new_id == HullTierSystem.FALLBACK_TIER_ID:
		for key: String in _default_hull_art_entries.keys():
			_art_entries[key] = (_default_hull_art_entries[key] as Dictionary).duplicate(true)
		_tier_beam_texture = null
	else:
		var cs: float = float(_grid.cell_size) if _grid != null else 64.0
		var win_scale: float = get_window_scale_factor(new_id)
		_override_tier_wall_entry(ART_DECK_FLOOR_KEY, hull_tiers.get_texture(new_id, "back_wall"), cs)
		_override_tier_window_entry(ART_WINDOW_KEY, hull_tiers.get_texture(new_id, "window"), cs, win_scale)
		_override_tier_window_entry(ART_BROKEN_WINDOW_KEY, hull_tiers.get_texture(new_id, "broken_window"), cs, win_scale)
		_override_tier_art_entry(ART_LEAK_HOLE_KEY, hull_tiers.get_texture(new_id, "breach"), cs)
		var ladder_tex: Texture2D = hull_tiers.get_texture(new_id, "ladder")
		_override_tier_ladder_entry(ART_LADDER_TOP_KEY, ladder_tex, cs, 0.0)
		_override_tier_ladder_entry(ART_LADDER_MID_KEY, ladder_tex, cs, 0.25)
		_override_tier_ladder_entry(ART_LADDER_BOTTOM_KEY, ladder_tex, cs, 0.5)
		_tier_beam_texture = hull_tiers.get_texture(new_id, "beam")

	# 2) 通知外部子视图（隔墙、屋顶护栏、船头/船尾）。
	if edges != null and is_instance_valid(edges) and edges.has_method("apply_hull_tier"):
		edges.apply_hull_tier(new_id, hull_tiers)
	for listener: Node in _hull_tier_listeners:
		if is_instance_valid(listener) and listener.has_method("apply_hull_tier"):
			listener.call("apply_hull_tier", new_id, hull_tiers)

	if _art_beam_layer != null and is_instance_valid(_art_beam_layer):
		_art_beam_layer.queue_redraw()
	if _art_window_back_layer != null and is_instance_valid(_art_window_back_layer):
		_art_window_back_layer.queue_redraw()
	_refresh_leak_overlays_tier()
	_refresh_block_tier_visuals()

	if changed:
		var is_upgrade: bool = allow_upgrade_notice and not is_override and old_index > 0 and new_index > old_index
		hull_tier_changed.emit(new_id, new_name, old_id, is_upgrade)
	return changed


## 按当前船体展示外观即时刷新所有已建建筑与预览幽灵图的世代贴图。
func _refresh_block_tier_visuals() -> void:
	var active_tier_id: String = hull_tiers.get_active_visual_tier_id() if hull_tiers != null else _current_hull_tier_id
	for visual_var: Variant in _visuals.values():
		var visual: BlockVisual = visual_var as BlockVisual
		if visual != null and is_instance_valid(visual):
			visual.apply_visual_tier(active_tier_id)
	if _preview != null and _preview.visible and _preview_ghost_card != null:
		set_preview_ghost(_preview_ghost_card, _preview_ghost_cell)


func _override_tier_wall_entry(key: String, texture: Texture2D, cell_size: float) -> void:
	if texture == null or not _default_hull_art_entries.has(key):
		return
	var entry: Dictionary = (_default_hull_art_entries[key] as Dictionary).duplicate(true)
	entry["texture"] = texture
	var tex_size: Vector2 = texture.get_size()
	if tex_size.x > 0.0 and tex_size.y > 0.0:
		# 裁去源图四周 4px 边缘暗角/亮边并叠加 1px 微量搭接，消除相邻舱壁间的竖向亮缝。
		var inset: float = minf(4.0, minf(tex_size.x, tex_size.y) * 0.1)
		var crop_size: Vector2 = tex_size - Vector2(inset * 2.0, inset * 2.0)
		entry["region_rect"] = Rect2(Vector2(inset, inset), crop_size)
		var bleed: float = 1.0
		entry["scale"] = Vector2((cell_size + bleed) / crop_size.x, (cell_size + bleed) / crop_size.y)
	_art_entries[key] = entry


func _override_tier_art_entry(key: String, texture: Texture2D, cell_size: float) -> void:
	if texture == null or not _default_hull_art_entries.has(key):
		return
	var entry: Dictionary = (_default_hull_art_entries[key] as Dictionary).duplicate(true)
	entry["texture"] = texture
	var tex_size: Vector2 = texture.get_size()
	if tex_size.x > 0.0 and tex_size.y > 0.0:
		entry["scale"] = Vector2(cell_size / tex_size.x, cell_size / tex_size.y)
	entry.erase("region_rect")
	_art_entries[key] = entry


func _override_tier_window_entry(key: String, texture: Texture2D, cell_size: float, scale_factor: float) -> void:
	if texture == null or not _default_hull_art_entries.has(key):
		return
	var entry: Dictionary = (_default_hull_art_entries[key] as Dictionary).duplicate(true)
	entry["texture"] = texture
	entry["anchor"] = "center"
	var tex_size: Vector2 = texture.get_size()
	if tex_size.x > 0.0 and tex_size.y > 0.0:
		var target_px: float = cell_size * scale_factor
		entry["scale"] = Vector2(target_px / tex_size.x, target_px / tex_size.y)
	entry.erase("region_rect")
	_art_entries[key] = entry


func _override_tier_ladder_entry(key: String, texture: Texture2D, cell_size: float, y_ratio: float) -> void:
	if texture == null or not _default_hull_art_entries.has(key):
		return
	var entry: Dictionary = (_default_hull_art_entries[key] as Dictionary).duplicate(true)
	entry["texture"] = texture
	var tex_size: Vector2 = texture.get_size()
	if tex_size.x > 0.0 and tex_size.y > 0.0:
		if tex_size.y > tex_size.x * 1.1:
			var crop_h: float = tex_size.x
			var crop_y: float = clampf(tex_size.y * y_ratio, 0.0, maxf(tex_size.y - crop_h, 0.0))
			entry["region_rect"] = Rect2(0.0, crop_y, tex_size.x, crop_h)
			var s: float = cell_size / tex_size.x
			entry["scale"] = Vector2(s, s)
		else:
			entry["scale"] = Vector2(cell_size / tex_size.x, cell_size / tex_size.y)
			entry.erase("region_rect")
	_art_entries[key] = entry


func _refresh_leak_overlays_tier() -> void:
	if not _art_entries.has(ART_LEAK_HOLE_KEY):
		return
	for raw_cell: Variant in _art_leak_sprites.keys():
		var cell: Vector2i = raw_cell as Vector2i
		var sprite: Sprite2D = _art_leak_sprites[raw_cell] as Sprite2D
		if is_instance_valid(sprite):
			_place_cell_sprite(sprite, ART_LEAK_HOLE_KEY, cell)
			sprite.z_index = maxi(ART_LEAK_HOLE_Z, Z_LAYER.FURNITURE + 1)
			sprite.visible = not _art_whitebox


## 某一格是否绘制了室内非楼板暗缝柔化层（自检用）。
func has_seam_softener_at(cell: Vector2i) -> bool:
	return _art_seam_cells.has(cell)


## 查询外缘立柱，可按 exterior_left / exterior_right 过滤。
func has_wall_pillar_at(cell: Vector2i, kind: String = "") -> bool:
	if not _art_wall_pillar_cells.has(cell):
		return false
	if kind.is_empty():
		return true
	var kinds: Array = _art_wall_pillar_cells[cell]
	return kinds.has(kind)


## 当前绘制的墙体厚木立柱总数（自检用）。
func get_wall_pillar_count() -> int:
	return _art_wall_pillar_entries.size()


## 某一格绘制的所有墙体立柱 / 水密木框条目（自检用）。
func get_wall_pillar_entries_at(cell: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in _art_wall_pillar_entries:
		if entry.get("cell", Vector2i(-999, -999)) == cell:
			result.append(entry)
	return result


## 通行结构视觉强化层当前是否处于可见状态（美术模式下为 true，F3 切白盒后为 false）。
func is_readability_overlay_visible() -> bool:
	return _art_beam_layer != null and is_instance_valid(_art_beam_layer) and _art_beam_layer.visible


# ============================================================
# N2：昼夜/停电三态氛围光影、涉水/舀水/水泵即时反馈与活跃危机脉冲框
# ============================================================

func _build_feedback_badges() -> void:
	if _interact_prompt_layer == null:
		return
	_wading_badge = _make_micro_badge(
		"WadingBadge",
		"涉水减速",
		Color(0.95, 0.88, 0.56, 1.0),
		Color(0.14, 0.11, 0.05, 0.88),
		Color(0.96, 0.74, 0.24, 0.90)
	)
	_bail_rate_badge = _make_micro_badge(
		"BailRateBadge",
		"-4%/s 舀水",
		Color(0.70, 0.96, 1.0, 1.0),
		Color(0.05, 0.14, 0.22, 0.90),
		Color(0.40, 0.90, 1.0, 0.92)
	)


func _make_micro_badge(
	node_name: String,
	text_val: String,
	font_col: Color,
	bg_col: Color,
	border_col: Color
) -> Label:
	var label: Label = Label.new()
	label.name = node_name
	label.text = text_val
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", font_col)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("outline_size", 2)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_col
	style.border_color = border_col
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	label.add_theme_stylebox_override("normal", style)
	label.visible = false
	_interact_prompt_layer.add_child(label)
	return label


func _refresh_atmosphere() -> void:
	var allow_outage: bool = (not _phase_synced) or (_current_phase == GameCycle.Phase.NIGHT)
	if _outage_rect != null and is_instance_valid(_outage_rect):
		_outage_rect.visible = _power_tripped and allow_outage

	if _art_backdrop != null and is_instance_valid(_art_backdrop):
		if _art_whitebox or _current_phase != GameCycle.Phase.NIGHT:
			_art_backdrop.modulate = ART_DAY_BACKDROP_MODULATE
		elif _power_tripped:
			_art_backdrop.modulate = ART_TRIPPED_BACKDROP_MODULATE
		else:
			_art_backdrop.modulate = ART_NIGHT_BACKDROP_MODULATE

	var show_night_warm: bool = (not _art_whitebox) and (_current_phase == GameCycle.Phase.NIGHT) and (not _power_tripped)
	var show_night_emergency: bool = (not _art_whitebox) and (_current_phase == GameCycle.Phase.NIGHT) and _power_tripped
	if _atmosphere_layer != null and is_instance_valid(_atmosphere_layer):
		_atmosphere_layer.visible = show_night_warm
		if show_night_warm:
			_atmosphere_layer.queue_redraw()
	if _emergency_glow_layer != null and is_instance_valid(_emergency_glow_layer):
		_emergency_glow_layer.visible = show_night_emergency
		if show_night_emergency:
			_emergency_glow_layer.queue_redraw()
	# 夜间分层融色状态机：白昼 0.0 旁路 / 常规通电夜各档生效 / 跳闸夜归 0.0（复用 _outage_rect）/ 复电恢复。
	_apply_night_mix()


## 绑定挂画覆盖层（ArtworkFrameOverlay），使其同一受 _refresh_atmosphere 驱动。
func bind_artwork_overlay(overlay: Node) -> void:
	_artwork_overlay_ref = overlay
	_apply_night_mix()


## 绑定背景结构附加节点（船体木壳 / 外廊栏杆），受同一 _refresh_atmosphere 状态机驱动。
func bind_night_mix_structure_extra(item: CanvasItem) -> void:
	if item == null or not is_instance_valid(item) or _night_mix_structure_extras.has(item):
		return
	_night_mix_structure_extras.append(item)
	_apply_night_mix()


## 夜间分层融色当前是否启用（自检用）。
func is_night_mix_active() -> bool:
	return _night_mix_active


## 同帧对照用：临时抑制 / 恢复 night_mix（仅截图对照，不影响昼夜、停电或任何玩法逻辑）。
func set_night_mix_suppressed(suppressed: bool) -> void:
	_night_mix_suppressed = suppressed
	_apply_night_mix()


func is_night_mix_suppressed() -> bool:
	return _night_mix_suppressed


## 夜间分层融色状态机唯一入口：由 _refresh_atmosphere() 联动驱动。
## 仅处理白名单贴图节点（结构/家具/收藏画/高亮大件/梯子与设备本体/挂画层）；
## 绝不触碰玩家、同伴、破洞贴花、水体、警报、水泵水柱、反馈徽章、传送门、预览、HUD 或光晕层。
func _apply_night_mix() -> void:
	if _grid == null:
		return
	var active: bool = (not _art_whitebox) and _current_phase == GameCycle.Phase.NIGHT and not _power_tripped and not _night_mix_suppressed
	_night_mix_active = active
	var structure_level: float = NightMix.LEVEL_STRUCTURE if active else 0.0
	var device_level: float = NightMix.LEVEL_DEVICE_OR_LADDER if active else 0.0
	# 1) 结构格贴图（木质底板 / 龙骨 / 屋檐 / 舷窗 / 梯子等）：按贴图键查集中映射表。
	for key: Variant in _art_cell_sprites.keys():
		var sprite: Sprite2D = _art_cell_sprites[key] as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			continue
		var art_key: String = _cell_art_key(key as Vector2i)
		var level: float = NightMix.level_for_cell_art_key(art_key) if active else 0.0
		NightMix.apply_to_canvas_item(sprite, 1.0, level)
	# 1b) 背景结构附加节点（船体木壳 / 外廊栏杆）：0.15。
	for extra: CanvasItem in _night_mix_structure_extras:
		if extra != null and is_instance_valid(extra):
			NightMix.apply_to_canvas_item(extra, 1.0, structure_level)
	# 2) 舱内木质底板背景 / 高架平台木踏板：0.15（白昼/跳闸 0.0）。
	for key: Variant in _art_cabin_sprites.keys():
		var cabin: Sprite2D = _art_cabin_sprites[key] as Sprite2D
		if cabin != null and is_instance_valid(cabin):
			NightMix.apply_to_canvas_item(cabin, 1.0, structure_level)
	for key: Variant in _art_platform_sprites.keys():
		var plat: Sprite2D = _art_platform_sprites[key] as Sprite2D
		if plat != null and is_instance_valid(plat):
			NightMix.apply_to_canvas_item(plat, 1.0, structure_level)
	# 3) 梯子：0.04。
	for key: Variant in _art_ladder_sprites.keys():
		var ladder: Sprite2D = _art_ladder_sprites[key] as Sprite2D
		if ladder != null and is_instance_valid(ladder):
			NightMix.apply_to_canvas_item(ladder, 1.0, device_level)
	# 4) 状态贴图方块（水泵外壳 / 配电箱 saisen_box / 防撞箱 / 减速垫等）。
	for key: Variant in _art_block_sprites.keys():
		var block_sprite: Sprite2D = _art_block_sprites[key] as Sprite2D
		if block_sprite == null or not is_instance_valid(block_sprite):
			continue
		var art_key: String = ""
		var occupant: GridModel.Occupant = _grid.get_occupant(int(key))
		if occupant != null:
			art_key = _block_art_key(occupant.block_type, _is_pump_redundant(occupant))
		elif _visuals.has(key):
			var mapped_visual: BlockVisual = _visuals[key] as BlockVisual
			if mapped_visual != null and is_instance_valid(mapped_visual):
				art_key = _block_art_key(mapped_visual.block_id, false)
		var block_level: float = NightMix.level_for_cell_art_key(art_key) if active else 0.0
		NightMix.apply_to_canvas_item(block_sprite, 1.0, block_level)
	# 5) BlockVisual（普通家具 / 收藏画 / 高亮大件 / 可操作设备 / 龙骨柱等）：节点自持 base 档位与 art_contrast。
	for key: Variant in _visuals.keys():
		var visual: BlockVisual = _visuals[key] as BlockVisual
		if visual != null and is_instance_valid(visual):
			visual.set_night_mix_active(active)
	# 6) 收藏画覆盖层（浅色画面 0.20）。
	if _artwork_overlay_ref != null and is_instance_valid(_artwork_overlay_ref) and _artwork_overlay_ref.has_method("set_night_mix_level"):
		_artwork_overlay_ref.call("set_night_mix_level", NightMix.LEVEL_ARTWORK if active else 0.0)


## 自检与调试用：某个占格实例的 BlockVisual。
func get_block_visual_for_occupant(occupant_id: int) -> BlockVisual:
	return _visuals.get(occupant_id, null) as BlockVisual


## 自检与调试用：某个占格实例的 GridView 级状态贴图（水泵 / 配电箱等）。
func get_art_block_sprite(occupant_id: int) -> Sprite2D:
	return _art_block_sprites.get(occupant_id, null) as Sprite2D


## 自检与调试用：某一格的格子贴图精灵。
func get_cell_art_sprite(cell: Vector2i) -> Sprite2D:
	return _art_cell_sprites.get(cell, null) as Sprite2D


func _update_atmosphere_layers() -> void:
	if _atmosphere_layer != null and is_instance_valid(_atmosphere_layer) and _atmosphere_layer.visible:
		_atmosphere_layer.queue_redraw()
	if _emergency_glow_layer != null and is_instance_valid(_emergency_glow_layer) and _emergency_glow_layer.visible:
		_emergency_glow_layer.queue_redraw()


func _on_draw_atmosphere_layer() -> void:
	if _atmosphere_layer == null or _grid == null or _art_whitebox:
		return
	var cell_size: float = float(_grid.cell_size)
	var flicker: float = 0.94 + 0.06 * sin(_flash_time * 3.4)

	# 1. 舱室内部微暖灯火洗色，与窗外冷夜海形成庇护所反差。
	if _flood != null:
		for compartment: FloodSystem.Compartment in _flood.get_compartments():
			for cell: Vector2i in compartment.cells:
				var rect: Rect2 = Rect2(
					float(cell.x) * cell_size,
					float(cell.y) * cell_size,
					cell_size,
					cell_size
				)
				_atmosphere_layer.draw_rect(rect, ART_NIGHT_CABIN_GLOW_OUTER, true)

	# 2. 塞钱箱主灯火与通电抽水泵工作灯晕。
	if _flood != null:
		for breaker: Vector2i in _flood.get_breaker_cells():
			var center: Vector2 = Vector2((float(breaker.x) + 0.5) * cell_size, (float(breaker.y) + 0.5) * cell_size)
			_draw_soft_halo(_atmosphere_layer, center, cell_size * 1.55 * flicker, ART_NIGHT_LANTERN_OUTER, ART_NIGHT_LANTERN_INNER)

	for occ_key: Variant in _visuals.keys():
		var occupant: GridModel.Occupant = _grid.get_occupant(int(occ_key))
		if occupant == null:
			continue
		if _is_pump_occupant(occupant) and not _is_pump_redundant(occupant):
			var p_center: Vector2 = Vector2(
				(float(occupant.origin.x) + float(occupant.size.x) * 0.5) * cell_size,
				(float(occupant.origin.y) + float(occupant.size.y) * 0.5) * cell_size
			)
			_draw_soft_halo(_atmosphere_layer, p_center, cell_size * 1.25 * flicker, ART_NIGHT_LANTERN_OUTER, ART_NIGHT_LANTERN_INNER)

	# 3. 合闸恢复供电瞬间短促暖光回闪（0.30s 衰减）。
	if _power_flash_timer > 0.0 and _flood != null:
		var t: float = clampf(_power_flash_timer / POWER_RECOVERY_FLASH_SEC, 0.0, 1.0)
		var flash_col: Color = Color(ART_POWER_FLASH_COLOR.r, ART_POWER_FLASH_COLOR.g, ART_POWER_FLASH_COLOR.b, ART_POWER_FLASH_COLOR.a * t)
		for compartment: FloodSystem.Compartment in _flood.get_compartments():
			for cell: Vector2i in compartment.cells:
				_atmosphere_layer.draw_rect(
					Rect2(float(cell.x) * cell_size, float(cell.y) * cell_size, cell_size, cell_size),
					flash_col,
					true
				)


func _on_draw_emergency_glow_layer() -> void:
	if _emergency_glow_layer == null or _grid == null or _art_whitebox:
		return
	var cell_size: float = float(_grid.cell_size)
	var player: Player = _resolve_player()
	if player != null:
		var p_center: Vector2 = player.get_body_center()
		_draw_soft_halo(
			_emergency_glow_layer,
			p_center,
			cell_size * 1.15,
			ART_TRIPPED_PLAYER_GLOW_OUTER,
			ART_TRIPPED_PLAYER_GLOW_INNER
		)
	if _flood != null:
		var pulse: float = 0.78 + 0.22 * sin(_flash_time * BREAKER_FLASH_SPEED)
		for breaker: Vector2i in _flood.get_breaker_cells():
			var b_center: Vector2 = Vector2((float(breaker.x) + 0.5) * cell_size, (float(breaker.y) + 0.5) * cell_size)
			var outer: Color = Color(ART_TRIPPED_BREAKER_GLOW.r, ART_TRIPPED_BREAKER_GLOW.g, ART_TRIPPED_BREAKER_GLOW.b, ART_TRIPPED_BREAKER_GLOW.a * pulse)
			var inner: Color = Color(1.0, 0.68, 0.34, 0.20 * pulse)
			_draw_soft_halo(_emergency_glow_layer, b_center, cell_size * 1.25, outer, inner)


func _draw_soft_halo(layer: Node2D, center: Vector2, radius: float, outer_col: Color, inner_col: Color) -> void:
	var steps: int = 5
	for i: int in range(steps):
		var t: float = float(i) / float(steps - 1)
		var r: float = radius * lerpf(1.0, 0.28, t)
		var base_col: Color = outer_col.lerp(inner_col, t)
		var col: Color = Color(base_col.r, base_col.g, base_col.b, base_col.a * (0.34 + 0.14 * t))
		layer.draw_circle(center, r, col)


func _update_feedback_visuals() -> void:
	if _grid == null:
		return
	var cell_size: float = float(_grid.cell_size)
	var player: Player = _resolve_player()

	# 1. 涉水减速判定（水位达到阈值且未踩在防滑垫或平台上）。
	_wading_active = false
	_bailing_active = false
	if player != null and player.is_active() and _flood != null:
		var p_cell: Vector2i = player.get_interaction_cell()
		_wading_active = _flood.get_wading_speed_multiplier(p_cell) < 0.999
		_bailing_active = player.is_bailing()

	if _wading_badge != null and is_instance_valid(_wading_badge):
		if _wading_active and player != null:
			_wading_badge.size = Vector2.ZERO
			_wading_badge.size = _wading_badge.get_minimum_size()
			var body_size: Vector2 = Vector2(cell_size * Player.BODY_RATIO.x, cell_size * Player.BODY_RATIO.y)
			var target: Vector2 = Vector2(
				player.position.x + (body_size.x - _wading_badge.size.x) * 0.5,
				player.position.y + body_size.y + 2.0
			)
			_wading_badge.position = _clamp_local_label_to_viewport(_wading_badge, target)
			_wading_badge.visible = true
		else:
			_wading_badge.visible = false

	if _bail_rate_badge != null and is_instance_valid(_bail_rate_badge):
		if _bailing_active and player != null and _flood != null:
			var rate_pct: float = _flood.get_active_manual_bail_pct_per_sec()
			_bail_rate_badge.text = "-%.2f%%/秒 舀水" % rate_pct
			_bail_rate_badge.size = Vector2.ZERO
			_bail_rate_badge.size = _bail_rate_badge.get_minimum_size()
			var body_size: Vector2 = Vector2(cell_size * Player.BODY_RATIO.x, cell_size * Player.BODY_RATIO.y)
			var side_x: float = player.position.x + body_size.x + 4.0
			var target: Vector2 = Vector2(side_x, player.position.y + 4.0)
			_bail_rate_badge.position = _clamp_local_label_to_viewport(_bail_rate_badge, target)
			_bail_rate_badge.visible = true
		else:
			_bail_rate_badge.visible = false

	# 2. 抽水泵运转态脉动（通电、非超限冗余且所在分舱水位 > 0% 时脉动并喷水，停电/冗余待机/干舱静止）。
	_working_pump_ids.clear()
	for occ_key: Variant in _visuals.keys():
		var occ_id: int = int(occ_key)
		var occupant: GridModel.Occupant = _grid.get_occupant(occ_id)
		if not _is_pump_occupant(occupant):
			continue
		var redundant: bool = _is_pump_redundant(occupant)
		var comp: FloodSystem.Compartment = _flood.get_compartment_at(occupant.origin) if _flood != null else null
		var working: bool = (not _power_tripped) and (not redundant) and comp != null and comp.level > 0.0
		if working:
			_working_pump_ids[occ_id] = occupant.origin
		var visual: BlockVisual = _visuals[occ_key] as BlockVisual
		if is_instance_valid(visual):
			visual.set_powered(not _power_tripped and not redundant)
		var sprite: Sprite2D = _art_block_sprites.get(occ_key, null) as Sprite2D
		if sprite != null and is_instance_valid(sprite) and not _art_whitebox:
			var art_key: String = _block_art_key(occupant.block_type, redundant)
			if _art_entries.has(art_key):
				var entry: Dictionary = _art_entries[art_key]
				var base_scale: Vector2 = entry["scale"]
				var anchor: String = entry["anchor"]
				var occ_rect: Rect2 = Rect2(
					Vector2(float(occupant.origin.x) * cell_size, float(occupant.origin.y) * cell_size),
					Vector2(float(occupant.size.x) * cell_size, float(occupant.size.y) * cell_size)
				)
				var pivot: Vector2 = _rect_anchor_point(anchor, occ_rect)
				if working and sprite.texture != null:
					var wave: float = sin(_flash_time * 9.0 + float(occ_id))
					sprite.scale = Vector2(base_scale.x * (1.0 + 0.045 * wave), base_scale.y * (1.0 - 0.045 * wave))
					var art_size: Vector2 = sprite.texture.get_size() * sprite.scale
					sprite.position = pivot - _anchor_offset(anchor, art_size)
				else:
					_place_art_sprite(sprite, art_key, pivot)
				sprite.z_index = Z_LAYER.FURNITURE
	_refresh_redundant_pump_badges()

	# 3. 夜间活跃危机跨层聚焦提示列表。
	_active_hazard_focus_entries.clear()
	var manager: HazardManager = _resolve_hazard_manager()
	if manager != null and _current_phase == GameCycle.Phase.NIGHT:
		for item: Interactable in manager.get_active_hazards():
			if is_instance_valid(item) and not item.is_resolved():
				_active_hazard_focus_entries.append({
					"cell": item.get_cell(),
					"kind": item.get_kind(),
				})

	if _feedback_layer != null and is_instance_valid(_feedback_layer):
		_feedback_layer.queue_redraw()
	if _hazard_focus_layer != null and is_instance_valid(_hazard_focus_layer):
		_hazard_focus_layer.queue_redraw()


func _on_draw_feedback_layer() -> void:
	if _feedback_layer == null or _grid == null:
		return
	var cell_size: float = float(_grid.cell_size)
	var player: Player = _resolve_player()

	# 1. 涉水脚下水花波纹。
	if _wading_active and player != null:
		var body_size: Vector2 = Vector2(cell_size * Player.BODY_RATIO.x, cell_size * Player.BODY_RATIO.y)
		var foot: Vector2 = player.position + Vector2(body_size.x * 0.5, body_size.y - 2.0)
		var speed_mul: float = 9.0 if player.is_moving() else 4.0
		var phase: float = fposmod(_flash_time * speed_mul, TAU)
		for ring: int in range(2):
			var t: float = fposmod(phase / TAU + float(ring) * 0.5, 1.0)
			var rx: float = 8.0 + t * 14.0
			var alpha: float = (1.0 - t) * 0.78
			var col: Color = Color(0.66, 0.93, 1.0, alpha)
			_feedback_layer.draw_line(
				Vector2(foot.x - rx, foot.y + 1.0),
				Vector2(foot.x + rx, foot.y + 1.0),
				col,
				1.6
			)
			_feedback_layer.draw_arc(foot, rx * 0.72, PI + 0.35, TAU - 0.35, 10, col, 1.4)
		if player.is_moving():
			var splash_y: float = absf(sin(_flash_time * 12.0)) * 6.0
			_feedback_layer.draw_circle(foot + Vector2(-10.0, -3.0 - splash_y), 1.8, Color(0.80, 0.96, 1.0, 0.85))
			_feedback_layer.draw_circle(foot + Vector2(10.0, -4.0 - splash_y * 0.8), 1.8, Color(0.80, 0.96, 1.0, 0.85))

	# 2. 手动按 E 舀水抛洒水花弧线。
	if _bailing_active and player != null:
		var body_size: Vector2 = Vector2(cell_size * Player.BODY_RATIO.x, cell_size * Player.BODY_RATIO.y)
		var origin: Vector2 = player.position + Vector2(body_size.x * 0.5, body_size.y * 0.55)
		var dir: float = -1.0 if _art_player_facing_left else 1.0
		for i: int in range(3):
			var cycle_t: float = fposmod(_flash_time * 2.6 + float(i) * 0.33, 1.0)
			var drop_x: float = origin.x + dir * (6.0 + cycle_t * 22.0)
			var drop_y: float = origin.y - sin(cycle_t * PI) * 18.0 + cycle_t * 6.0
			var col: Color = Color(0.55, 0.94, 1.0, (1.0 - cycle_t * 0.7) * 0.92)
			_feedback_layer.draw_circle(Vector2(drop_x, drop_y), 2.6 - cycle_t * 1.0, col)
		_feedback_layer.draw_arc(
			origin + Vector2(dir * 12.0, -2.0),
			14.0,
			-PI * 0.75 if dir > 0.0 else -PI * 0.25,
			-PI * 0.15 if dir > 0.0 else -PI * 0.85,
			10,
			Color(0.75, 0.97, 1.0, 0.78),
			1.8
		)

	# 3. 抽水泵实际工作时排水水柱线条。
	for occ_id: Variant in _working_pump_ids.keys():
		var cell: Vector2i = _working_pump_ids[occ_id] as Vector2i
		var spout: Vector2 = Vector2((float(cell.x) + 0.76) * cell_size, (float(cell.y) + 0.36) * cell_size)
		for k: int in range(3):
			var jet_t: float = fposmod(_flash_time * 3.2 + float(k) * 0.33, 1.0)
			var jx: float = spout.x + jet_t * 14.0
			var jy: float = spout.y - sin(jet_t * PI) * 7.0 + jet_t * 10.0
			var jet_col: Color = Color(0.45, 0.94, 1.0, (1.0 - jet_t * 0.65) * 0.9)
			_feedback_layer.draw_circle(Vector2(jx, jy), 2.2, jet_col)
		_feedback_layer.draw_line(
			spout,
			spout + Vector2(8.0, -2.0 + sin(_flash_time * 14.0) * 1.5),
			Color(0.72, 0.97, 1.0, 0.85),
			2.0
		)


func _on_draw_hazard_focus_layer() -> void:
	if _hazard_focus_layer == null or _grid == null or _active_hazard_focus_entries.is_empty():
		return
	var cell_size: float = float(_grid.cell_size)
	var pulse: float = 0.5 + 0.5 * sin(_flash_time * 6.0)
	var arm: float = 11.0
	for entry: Dictionary in _active_hazard_focus_entries:
		var cell: Vector2i = entry["cell"] as Vector2i
		var kind: StringName = entry["kind"] as StringName
		var base_col: Color = Color(1.0, 0.62, 0.22) if kind == &"window_threat" else Color(0.38, 0.88, 1.0)
		var col: Color = Color(base_col.r, base_col.g, base_col.b, 0.48 + 0.44 * pulse)
		var pad: float = 2.0 - pulse * 1.0
		var x0: float = float(cell.x) * cell_size + pad
		var y0: float = float(cell.y) * cell_size + pad
		var x1: float = float(cell.x + 1) * cell_size - pad
		var y1: float = float(cell.y + 1) * cell_size - pad
		# 四角 L 形呼吸聚焦框（不遮挡破洞/破窗贴图中心）。
		_hazard_focus_layer.draw_line(Vector2(x0, y0), Vector2(x0 + arm, y0), col, 2.2)
		_hazard_focus_layer.draw_line(Vector2(x0, y0), Vector2(x0, y0 + arm), col, 2.2)
		_hazard_focus_layer.draw_line(Vector2(x1, y0), Vector2(x1 - arm, y0), col, 2.2)
		_hazard_focus_layer.draw_line(Vector2(x1, y0), Vector2(x1, y0 + arm), col, 2.2)
		_hazard_focus_layer.draw_line(Vector2(x0, y1), Vector2(x0 + arm, y1), col, 2.2)
		_hazard_focus_layer.draw_line(Vector2(x0, y1), Vector2(x0, y1 - arm), col, 2.2)
		_hazard_focus_layer.draw_line(Vector2(x1, y1), Vector2(x1 - arm, y1), col, 2.2)
		_hazard_focus_layer.draw_line(Vector2(x1, y1), Vector2(x1, y1 - arm), col, 2.2)


## 当前氛围光照状态名（自检用："whitebox" / "day" / "night_powered" / "night_tripped"）。
func get_lighting_state_name() -> String:
	if _art_whitebox:
		return "whitebox"
	if _current_phase != GameCycle.Phase.NIGHT:
		return "day"
	if _power_tripped:
		return "night_tripped"
	return "night_powered"


func get_backdrop_modulate() -> Color:
	if _art_backdrop == null or not is_instance_valid(_art_backdrop):
		return Color.WHITE
	return _art_backdrop.modulate


func is_atmosphere_glow_visible() -> bool:
	return _atmosphere_layer != null and is_instance_valid(_atmosphere_layer) and _atmosphere_layer.visible


func is_emergency_glow_visible() -> bool:
	return _emergency_glow_layer != null and is_instance_valid(_emergency_glow_layer) and _emergency_glow_layer.visible


func get_power_flash_remaining() -> float:
	return _power_flash_timer


func is_wading_feedback_shown() -> bool:
	return _wading_active and _wading_badge != null and is_instance_valid(_wading_badge) and _wading_badge.visible


func is_bail_feedback_shown() -> bool:
	return _bailing_active and _bail_rate_badge != null and is_instance_valid(_bail_rate_badge) and _bail_rate_badge.visible


func is_pump_working_visual(occupant_id: int) -> bool:
	return _working_pump_ids.has(occupant_id)


func is_pump_glowing_visual(occupant_id: int) -> bool:
	if _art_whitebox or _current_phase != GameCycle.Phase.NIGHT or _power_tripped or _grid == null:
		return false
	var occupant: GridModel.Occupant = _grid.get_occupant(occupant_id)
	return _is_pump_occupant(occupant) and not _is_pump_redundant(occupant)


func is_pump_redundant_badge_shown(occupant_id: int) -> bool:
	var badge: Label = _redundant_pump_badges.get(occupant_id, null) as Label
	return badge != null and is_instance_valid(badge) and badge.visible


func get_pump_redundant_badge_text(occupant_id: int) -> String:
	var badge: Label = _redundant_pump_badges.get(occupant_id, null) as Label
	if badge == null or not is_instance_valid(badge) or not badge.visible:
		return ""
	return badge.text


func get_redundant_pump_badge_count() -> int:
	var count: int = 0
	for key: Variant in _redundant_pump_badges.keys():
		var badge: Label = _redundant_pump_badges[key] as Label
		if badge != null and is_instance_valid(badge) and badge.visible:
			count += 1
	return count


func _refresh_redundant_pump_badges() -> void:
	if _feedback_layer == null or _grid == null:
		return
	var cell_size: float = float(_grid.cell_size)
	var active_ids: Dictionary = {}
	for occ_key: Variant in _visuals.keys():
		var occ_id: int = int(occ_key)
		var occupant: GridModel.Occupant = _grid.get_occupant(occ_id)
		if not _is_pump_redundant(occupant):
			continue
		active_ids[occ_id] = true
		var badge: Label = _redundant_pump_badges.get(occ_id, null) as Label
		if badge == null or not is_instance_valid(badge):
			badge = _make_redundant_pump_badge(occ_id)
			_feedback_layer.add_child(badge)
			_redundant_pump_badges[occ_id] = badge
		badge.size = Vector2.ZERO
		badge.size = badge.get_minimum_size()
		var target: Vector2 = Vector2(
			(float(occupant.origin.x) + float(occupant.size.x) * 0.5) * cell_size - badge.size.x * 0.5,
			float(occupant.origin.y) * cell_size - badge.size.y - 2.0
		)
		badge.position = _clamp_local_label_to_viewport(badge, target)
		badge.visible = true
	for key: Variant in _redundant_pump_badges.keys():
		if active_ids.has(key):
			continue
		var stale: Label = _redundant_pump_badges[key] as Label
		_redundant_pump_badges.erase(key)
		if is_instance_valid(stale):
			stale.queue_free()


func _make_redundant_pump_badge(occupant_id: int) -> Label:
	var label: Label = Label.new()
	label.name = "RedundantPumpBadge_%d" % occupant_id
	label.text = "超限待机"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.62, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("outline_size", 2)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.14, 0.10, 0.90)
	style.border_color = Color(0.86, 0.66, 0.34, 0.88)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	label.add_theme_stylebox_override("normal", style)
	label.visible = false
	return label


func get_active_hazard_focus_count() -> int:
	return _active_hazard_focus_entries.size()


func get_hazard_focus_layer_z() -> int:
	return _hazard_focus_layer.z_index if _hazard_focus_layer != null else 0
