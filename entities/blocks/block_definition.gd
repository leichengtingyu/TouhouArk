
class_name BlockDefinition
extends RefCounted
## 单种测试方块的定义（来自 data/blocks_data.json）。
##
## 只存数据，不含任何节点或表现逻辑；渲染见 entities/blocks/block_visual.gd。

var id: StringName = &""
var display_name: String = ""
## 占地尺寸（格）。1×1 / 2×1 / 2×2 等。
var size: Vector2i = Vector2i(1, 1)
var clears_internal_h_edges := false
var structure_back := false
var full_cell_art := false
var outline_glow: Dictionary = {}
var span_decks := false
## Optional number of supported deck rows when the card size describes the visible sprite.
var deck_span := 0
## 是否阻挡通行。
var blocking: bool = false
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
var motif := ""


## 一行摘要，用于 HUD 与方块表面文字。
func describe() -> String:
	return "%s（%d×%d）" % [display_name, size.x, size.y]

var owner_crew_id: StringName = &""


func occupied_size() -> Vector2i:
	return size
