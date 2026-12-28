
class_name BlockDefinition
extends RefCounted
## 单种测试方块的定义（来自 data/blocks_data.json）。
##
## 只存数据，不含任何节点或表现逻辑；渲染见 entities/blocks/block_visual.gd。

var id: StringName = &""
var display_name: String = ""
## 占地尺寸（格）。1×1 / 2×1 / 2×2 等。
var size: Vector2i = Vector2i(1, 1)
var cell_offsets: Array[Vector2i] = []
var contraption_chips: Array[Dictionary] = []
var daily_prep: Dictionary = {}
var counter_tags: Array[String] = []
var clears_internal_h_edges := false
var structure_back := false
var full_cell_art := false
var outline_glow: Dictionary = {}
var span_decks := false
## Optional number of supported deck rows when the card size describes the visible sprite.
var deck_span := 0
var passable := true
var blocks_water := false
var weight_class := "heavy"
var occludes_porthole := false
var art_width_ratio := 1.0
var art_contrast := 1.0
var exclusive_group := ""
var exclusive_lock_mode := ""
## 兼容白盒占位和旧调用。寻路使用 passable。
var blocking: bool:
	get: return not passable
	set(value): passable = not value
## 通行速度倍率（1.0 = 原速，0.5 = 减速）。
var speed_multiplier: float = 1.0
## 白盒占位色（后续换贴图时只改表现层）。
var color: Color = Color.WHITE
## 占格槽位层（M2 起）：floor_solid / floor_mat / wall_mount。
var slot_layer: StringName = &"floor_solid"
## 原子词条（M2 起），如 "solid_body" / "flood_walkway" / "water_barrier"。
var traits: Array[String] = []
## 荒诞备注，纯风味文本。
var note: String = ""
## 域级贴图键（可选，优先于 BlockVisual 旧映射）。
var art_key: String = ""
## 建造栏所属页签（"normal" / "special"）。
var build_tab: String = "normal"
## 建造栏短名（可选）。
var hide_from_build_bar := false
var unlock_quote := ""
var short_name: String = ""
## 建造栏效果说明（可选）。
var description: String = ""
var is_power_source: bool = false
var power_range_x: int = 0
var power_range_y: int = 0
var power_capacity: int = 0
var power_trip_threshold_bonus_pct: float = 0.0
var consumes_power: bool = false
var power_draw := 1
var pump_rate_mult := 1.0
var weight := -1.0 # 未指定时沿用旧船体重量表。
var buoyancy_bonus := 0.0
var span_stress_reduction := 0.0
## 通用正交结构承重值：仅由 data/blocks 卡带字段驱动的软约束，禁止按方块 ID 判断。
var structural_support := 0.0
var wall_mounted := false
class PortalLink:
	var enabled := false
	var group: StringName
	var cooldown_sec := 1.2
	var path_cost_cells := 1.0

var portal_link := PortalLink.new()
var interlock_reset_scope := ""
var open_sky_only := false
var outer_edge_only := false
var bottom_deck_only := false
## 通用摆放域：缺失时默认 ["indoor"]。支持 indoor / roof / external_mount / cantilever 组合。
var placement_zone: Array[String] = ["indoor"]
## 是否允许竹梯类可攀爬卡带穿过层内/层间平台；默认 false 保持旧互斥。
var allows_platform_pass := false
## 是否启用蒸汽工坊白昼应急道具锻造能力（纯数据驱动，禁止硬编码设施 ID）。
var enables_workshop_crafting := false
## 可选建造菜单分组标签（如 "fortress" -> 海上堡垒）。
var build_group: String = ""
var required_hull_tier: int = 1
var external_mount_floor: int = -1
var motif := ""
## 设施按船体展示世代自动换肤的贴图路径映射（tier_id -> 贴图路径），纯数据驱动。
var tier_texture_paths: Dictionary = {}
## 挑台设施是否按所在船舷自动朝向外海（左侧朝左、右侧朝右）及源图默认朝向（"left" / "right"）。
var face_outward_on_cantilever: bool = false
var default_facing: String = "left"
## 仅限建造在每层最外侧临海格（挑台或最外露台，外侧一格必须为纯海空）。
var outermost_sea_edge_only: bool = false
## 夜间通电打捞收益（纯数据驱动，黎明结算统一汇总发放）。
var night_salvage_scrap: int = 0
var night_salvage_requires_power: bool = false


## 解析指定船体展示世代对应的设施换肤路径；未配置返回空串（回退默认贴图）。
func resolve_tier_texture_path(visual_tier_id: String) -> String:
	if visual_tier_id.is_empty() or tier_texture_paths.is_empty():
		return ""
	return str(tier_texture_paths.get(visual_tier_id, "")).strip_edges()


## 是否为挑台独占设施（仅允许放在 cantilever 域）。
func is_cantilever_only() -> bool:
	return placement_zone.size() == 1 and placement_zone[0] == "cantilever"


## 一行摘要，用于 HUD 与方块表面文字。
func describe() -> String:
	return "%s（%d×%d）" % [display_name, size.x, size.y]


## 统一电力文案：供电设施「提供电力 +X（电源）」，耗电设施「消耗电力 -X」，视觉口径一致。
func power_wording() -> String:
	if is_power_source:
		return "提供电力 +%d（电源）" % maxi(power_capacity, 0)
	if consumes_power:
		return "消耗电力 -%d" % maxi(power_draw, 1)
	return ""


## 设施建造成本说明（悬停与建造面板共用，保持与数值真源同源）。
func build_tooltip_text() -> String:
	var lines := PackedStringArray()
	lines.append("%s（%d×%d）" % [display_name, size.x, size.y])
	if description != "":
		lines.append(description)
	var power_text: String = power_wording()
	if power_text != "":
		lines.append(power_text)
	if is_power_source and (power_range_x > 0 or power_range_y > 0):
		lines.append("供电范围：左右 %d 格 · 上下 %d 层" % [power_range_x, power_range_y])
	if note != "":
		lines.append(note)
	return "\n".join(lines)

var owner_crew_id: StringName = &""


func occupied_size() -> Vector2i:
	return size


func get_occupied_offsets() -> Array[Vector2i]:
	return CellFootprint.offsets(occupied_size(), cell_offsets)


func get_occupied_cells(origin: Vector2i, row_step: int = 1) -> Array[Vector2i]:
	return CellFootprint.cells(origin, occupied_size(), row_step, cell_offsets)


func allows_zone(zone: String) -> bool:
	return placement_zone.has(zone)
