extends RefCounted
## v0.1.2 夜间分层融色（night_mix）单一真源：集中式档位映射表 + 有限份共享 ShaderMaterial 缓存。
##
## 职责边界：
## - 只驱动 shader 的 night_mix 分级（白昼 / 跳闸夜 = 0.0 完全旁路；常规通电夜应用各档）；
## - 不修改任何家具 JSON、不改动数值逻辑、不创建逐帧材质（按 (contrast, night_mix, night_ink) 共享缓存）；
## - 禁止硬编码具体方块 ID：档位一律由 BlockDefinition 元数据（traits / span_decks / is_power_source 等）推导；
## - 排除名单（玩家 / 同伴 / 破洞 / 水 / 警报 / 传送门 / 预览 / HUD / 光晕等）绝不通过本 helper 挂载。

const SHADER_PATH: String = "res://entities/blocks/wood_retreat.gdshader"
const SHADER: Shader = preload("res://entities/blocks/wood_retreat.gdshader")

## 低饱和墨青（首轮默认值）。
const NIGHT_INK: Color = Color(0.14, 0.19, 0.24, 1.0)
const EPSILON: float = 0.0001

## —— 集中式档位映射（首轮不改 39 个家具 JSON）——
## 舱内木质底板、背景结构：0.15（建议范围 12%～18%）
const LEVEL_STRUCTURE: float = 0.15
## 普通静态家具、装饰：0.10（建议范围 8%～14%）
const LEVEL_FURNITURE: float = 0.10
## 收藏画（art_frame_2x1 / artwork_frame_overlay.gd 浅色画面）：0.20（建议范围 18%～24%）
const LEVEL_ARTWORK: float = 0.20
## 高亮大件（首轮仅明确纳入跨层大件，即 BAKA 制冷器）：0.22（建议范围 18%～26%）
const LEVEL_HIGHLIGHT_BIG: float = 0.22
## 梯子、可操作设备本体（泵外壳、配电箱、蓄电柜、联锁盘等）：0.04（建议范围 0%～6%）
const LEVEL_DEVICE_OR_LADDER: float = 0.04
## 绝对 0.0 排除。
const LEVEL_EXCLUDED: float = 0.0

## 绝对排除的贴图键（破洞贴花）。
const EXCLUDED_ART_KEYS: Array[String] = ["hull_leak_hole"]

## 结构 / 梯子 / 设备的贴图键映射（其余未知贴图键默认按普通静态装饰 0.10）。
## 注：此处只放美术清单/状态贴图键，不写任何具体方块 ID。
const CELL_ART_LEVELS: Dictionary = {
	"deck_floor": 0.15,
	"deck_roof": 0.15,
	"hull_keel": 0.15,
	"porthole_window": 0.15,
	"porthole_window_broken": 0.15,
	"catwalk_platform": 0.15,
	"ladder_top": 0.04,
	"ladder_mid": 0.04,
	"ladder_bottom": 0.04,
	"water_pump_on": 0.04,
	"water_pump_off": 0.04,
	"saisen_box": 0.04,
	"crash_crate": 0.10,
	"anti_slip_mat": 0.10,
}

## 有限份共享材质缓存：key = contrast|night_mix|ink_r|ink_g|ink_b。
static var _material_cache: Dictionary = {}


## 方块定义 -> 融色档位（纯元数据推导，零具体方块 ID）。
## - 传送门（portal_link.enabled）→ 0.0 绝对排除（含其紫色描边 / 关联虚线弧提示）；
## - 跨层大件（span_decks / deck_span >= 2）→ 0.22 高亮大件（首轮即 BAKA 制冷器）；
## - 收藏画（traits 含 art_frame）→ 0.20；
## - 可操作设备（powered_pump / main_breaker / is_power_source / consumes_power / interlock_reset_scope）→ 0.04；
## - 背景结构（structure_back）→ 0.15；
## - 其余静态家具 / 装饰 → 0.10。
static func level_for_definition(definition: BlockDefinition) -> float:
	if definition == null:
		return LEVEL_EXCLUDED
	return level_for_meta({
		"portal": definition.portal_link != null and definition.portal_link.enabled,
		"span_decks": definition.span_decks or definition.deck_span >= 2,
		"traits": definition.traits,
		"is_power_source": definition.is_power_source,
		"consumes_power": definition.consumes_power,
		"interlock": definition.interlock_reset_scope,
		"structure_back": definition.structure_back,
	})


## 按卡片元数据判定档位（不依赖节点与具体 ID，便于自检）。
static func level_for_meta(meta: Dictionary) -> float:
	if bool(meta.get("portal", false)):
		return LEVEL_EXCLUDED
	if bool(meta.get("span_decks", false)):
		return LEVEL_HIGHLIGHT_BIG
	var traits: Array = meta.get("traits", []) as Array
	if traits.has("art_frame"):
		return LEVEL_ARTWORK
	if traits.has("powered_pump") or traits.has("main_breaker") \
			or bool(meta.get("is_power_source", false)) or bool(meta.get("consumes_power", false)) \
			or str(meta.get("interlock", "")) != "":
		return LEVEL_DEVICE_OR_LADDER
	if bool(meta.get("structure_back", false)):
		return LEVEL_STRUCTURE
	return LEVEL_FURNITURE


## 结构格子 / 梯子 / 状态贴图键 -> 融色档位。
static func level_for_cell_art_key(key: String) -> float:
	if key == "" or EXCLUDED_ART_KEYS.has(key):
		return LEVEL_EXCLUDED
	if CELL_ART_LEVELS.has(key):
		return float(CELL_ART_LEVELS[key])
	if key.begins_with("ladder_"):
		return LEVEL_DEVICE_OR_LADDER
	if key.begins_with("hull_") or key.begins_with("deck_") or key.begins_with("catwalk_") \
			or key.begins_with("porthole_") or key.begins_with("thin_bulkhead"):
		return LEVEL_STRUCTURE
	return LEVEL_FURNITURE


## 取得（或创建）共享 ShaderMaterial；night_mix=0 且 contrast=1 时返回 null（完全旁路）。
static func get_material(contrast: float = 1.0, night_mix: float = 0.0, night_ink: Color = NIGHT_INK) -> ShaderMaterial:
	var c: float = clampf(contrast, 0.0, 1.0)
	var m: float = clampf(night_mix, 0.0, 1.0)
	if m <= EPSILON and is_equal_approx(c, 1.0):
		return null
	var key: String = "%0.3f|%0.3f|%0.3f|%0.3f|%0.3f" % [c, m, night_ink.r, night_ink.g, night_ink.b]
	if _material_cache.has(key):
		return _material_cache[key] as ShaderMaterial
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("contrast", c)
	mat.set_shader_parameter("night_mix", m)
	mat.set_shader_parameter("night_ink", Vector3(night_ink.r, night_ink.g, night_ink.b))
	_material_cache[key] = mat
	return mat


## 给一个 CanvasItem 应用（或清除）夜间融色材质；none 时置空 material 完全旁路。
static func apply_to_canvas_item(item: CanvasItem, contrast: float, night_mix: float) -> void:
	if item == null or not is_instance_valid(item):
		return
	item.material = get_material(contrast, night_mix)


## 当前缓存的共享材质份数（自检用）。
static func get_cached_material_count() -> int:
	return _material_cache.size()


## 清空材质缓存（仅自检 / 场景退出清理用）。
static func clear_material_cache() -> void:
	_material_cache.clear()


## 从节点材质读取实际生效的 night_mix（无材质返回 0.0；自检用）。
static func read_night_mix(item: CanvasItem) -> float:
	if item == null or not is_instance_valid(item):
		return 0.0
	var mat: Material = item.material
	if mat is ShaderMaterial:
		var v: Variant = (mat as ShaderMaterial).get_shader_parameter("night_mix")
		if v is float or v is int:
			return float(v)
	return 0.0
