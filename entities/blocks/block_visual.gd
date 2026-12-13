class_name BlockVisual
extends Node2D
## 单个方块的纯色占位表现：ColorRect 底色 + Label 文字（名称与尺寸）。
##
## 职责边界：
## - 只读 GridModel.Occupant 与 BlockDefinition，自己不改任何占格数据；
## - 换贴图 / 换美术只动这个文件，不影响 GridModel 的判定逻辑。
## - 视觉实例由上层按 occupant_id 索引管理。
##
## 排版约定（M2 Step 1.7）：
## - 墙面挂件（wall_mount）渲染在格子的右上 / 上半局部区域；
## - 地面物体（floor_solid / floor_mat）渲染在占地范围的下半区域；
##   两者同格共存时不再叠成一团。
## - 白盒标签只留名称与尺寸，清理掉 “通行×1.00” 这类冗余调试文本。

const INSET: int = 2
const FONT_SIZE: int = 11
## 地面物体只占占地范围的下半区域（贴底）。
const GROUND_HEIGHT_RATIO: float = 0.58
## 墙面挂件贴在右上角：只占宽度与高度的一部分。
const WALL_MOUNT_WIDTH_RATIO: float = 0.58
const WALL_MOUNT_HEIGHT_RATIO: float = 0.40
## Batch 3 方块id -> 美术清单键映射（缺图自动回退白盒）。
const ART_BLOCK_KEYS: Dictionary = {
	&"wall_gear_1x1": "wall_gear",
	&"bulkhead_2x2": "bulkhead",
}

static var _shared_art_library: CrewArtLibrary = null

var occupant_id: int = 0
var block_id: StringName = &""

var _rect: ColorRect = null
var _label: Label = null
var _art_sprite: Sprite2D = null
var ornament: Node2D
var _art_key: String = ""
var _whitebox_override: bool = false
var _use_whitebox_override: bool = false
var _syncing_art: bool = false
var _bound_grid_view: Node = null
var _is_portal := false

## 断电表现用的原始色与原始文字（视图零状态：只按外部指令切换）。
var _base_color: Color = Color.WHITE
var _base_text: String = ""
var _is_powered_device: bool = false
var _powered: bool = true


## 按占格记录与方块定义搭建视觉节点。
func setup(occupant: GridModel.Occupant, definition: BlockDefinition, cell_size: int) -> void:
	if occupant == null or definition == null:
		push_error("BlockVisual: setup 参数无效")
		return

	occupant_id = occupant.id
	block_id = definition.id

	position = Vector2(occupant.origin) * cell_size
	var bounds := FurnitureSpace.bounds(occupant.origin, occupant.size, occupant.row_step)
	var pixel_size := Vector2(bounds.size) * cell_size
	var top := Vector2(bounds.position - occupant.origin) * cell_size
	var full_size: Vector2 = pixel_size - Vector2(INSET * 2, INSET * 2)
	var rect_position: Vector2 = Vector2(INSET, INSET)
	var rect_size: Vector2 = full_size
	match definition.slot_layer:
		GridModel.SLOT_WALL_MOUNT:
			rect_size = Vector2(full_size.x * WALL_MOUNT_WIDTH_RATIO, full_size.y * WALL_MOUNT_HEIGHT_RATIO)
			rect_position = Vector2(INSET + full_size.x - rect_size.x, INSET)
		GridModel.SLOT_FLOOR_SOLID, GridModel.SLOT_FLOOR_MAT:
			rect_size = Vector2(full_size.x, full_size.y * GROUND_HEIGHT_RATIO)
			rect_position = Vector2(INSET, INSET + full_size.y - rect_size.y)

	_rect = ColorRect.new()
	_rect.color = definition.color
	_rect.position = top + rect_position
	_rect.size = rect_size
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

	_label = Label.new()
	_label.text = _build_text(occupant, definition)
	_label.position = top + rect_position
	_label.size = rect_size
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 开启文本裁剪：白盒家具名再长也不会溢出到邻格。
	_label.clip_text = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 3)
	add_child(_label)

	_base_color = definition.color
	_base_text = _label.text
	_is_powered_device = definition.traits.has("powered_pump") or definition.id == &"pump_1x1"
	_art_key = definition.art_key.strip_edges()
	_is_portal = definition.portal_link.enabled

	if definition.motif != "" or definition.wall_mounted or occupant.row_step < 0 or _is_portal:
		ornament = preload("res://entities/blocks/furniture_ornament.gd").new()
		add_child(ornament)
		ornament.setup(definition, Rect2(top, pixel_size))
		rebind_occupant(occupant)
	else:
		_setup_art_sprite(pixel_size)
	if _art_sprite != null or ornament != null:
		_rect.visibility_changed.connect(_on_whitebox_child_visibility_changed)
		_label.visibility_changed.connect(_on_whitebox_child_visibility_changed)
		_bind_grid_view_signals()
		_sync_art_visibility()


func rebind_occupant(occupant: GridModel.Occupant) -> void:
	if _is_portal:
		ornament.bind_portal(occupant)


static func _get_art_library() -> CrewArtLibrary:
	if _shared_art_library == null:
		_shared_art_library = CrewArtLibrary.new()
		_shared_art_library.load_from_manifest()
	return _shared_art_library


func _refresh_signature() -> void:
	_art_sprite.texture = _get_art_library().get_texture(_art_key)


func _setup_art_sprite(pixel_size: Vector2) -> void:
	if _art_key.is_empty():
		_art_key = str(ART_BLOCK_KEYS.get(block_id, ""))
	if _art_key.is_empty():
		return
	var lib: CrewArtLibrary = _get_art_library()
	if not lib.has_entry(_art_key):
		return
	var tex: Texture2D = lib.get_texture(_art_key)
	if tex == null:
		return
	_art_sprite = Sprite2D.new()
	_art_sprite.name = "Art_" + _art_key
	_art_sprite.texture = tex
	EventBus.signature_art_changed.connect(_refresh_signature)
	_art_sprite.centered = false
	var art_scale: Vector2 = lib.get_scale(_art_key)
	if lib.is_domain_entry(_art_key):
		var tex_size: Vector2 = tex.get_size()
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var fit_scale: float = minf(pixel_size.x / tex_size.x, pixel_size.y / tex_size.y)
			art_scale = Vector2(fit_scale, fit_scale)
	_art_sprite.scale = art_scale
	_art_sprite.z_index = lib.get_z_index(_art_key)
	var art_size: Vector2 = tex.get_size() * art_scale
	var anchor: String = lib.get_anchor(_art_key)
	_art_sprite.position = _anchor_pivot(anchor, pixel_size) - _anchor_offset(anchor, art_size)
	add_child(_art_sprite)


func _anchor_pivot(anchor: String, box_size: Vector2) -> Vector2:
	match anchor:
		"center":
			return box_size * 0.5
		"top_center":
			return Vector2(box_size.x * 0.5, 0.0)
		"bottom_left":
			return Vector2(0.0, box_size.y)
		"top_left":
			return Vector2.ZERO
		_:
			return Vector2(box_size.x * 0.5, box_size.y)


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
		_:
			return Vector2(art_size.x * 0.5, art_size.y)


func _enter_tree() -> void:
	if _art_sprite == null and ornament == null:
		return
	_bind_grid_view_signals()
	if _rect != null:
		_sync_art_visibility()


func _bind_grid_view_signals() -> void:
	var view: Node = _resolve_grid_view()
	if view == null or view == _bound_grid_view:
		return
	_bound_grid_view = view
	for prop_name: String in ["_art_beam_layer", "_frame_layer"]:
		var layer: Variant = view.get(prop_name)
		if layer is CanvasItem:
			var item: CanvasItem = layer as CanvasItem
			if not item.visibility_changed.is_connected(_sync_art_visibility):
				item.visibility_changed.connect(_sync_art_visibility)


func _resolve_grid_view() -> Node:
	var cur: Node = get_parent()
	while cur != null:
		if cur.has_method("is_art_whitebox_mode"):
			return cur
		cur = cur.get_parent()
	return null


func _is_whitebox_active() -> bool:
	if _use_whitebox_override:
		return _whitebox_override
	var view: Node = _resolve_grid_view()
	if view != null:
		return bool(view.call("is_art_whitebox_mode"))
	return false


func _on_whitebox_child_visibility_changed() -> void:
	if _syncing_art:
		return
	_sync_art_visibility()


func _sync_art_visibility() -> void:
	if _syncing_art:
		return
	var has_art: bool = _art_sprite != null and is_instance_valid(_art_sprite) and _art_sprite.texture != null
	if not has_art and ornament == null:
		return
	_syncing_art = true
	var whitebox: bool = _is_whitebox_active()
	var show_art: bool = not whitebox
	if ornament != null:
		ornament.visible = show_art
	else:
		_art_sprite.visible = show_art
	if _rect != null and is_instance_valid(_rect):
		_rect.visible = not show_art
	if _label != null and is_instance_valid(_label):
		_label.visible = not show_art
	_syncing_art = false


func set_whitebox_mode(whitebox: bool) -> void:
	_use_whitebox_override = true
	_whitebox_override = whitebox
	_sync_art_visibility()


func get_art_key() -> String:
	return _art_key


func has_art_sprite() -> bool:
	return _art_sprite != null and is_instance_valid(_art_sprite)


func is_art_shown() -> bool:
	return ornament.visible if ornament != null else has_art_sprite() and _art_sprite.visible


## 白盒标签：墙挂件只显示名称；地面物体显示名称与占地尺寸。
func _build_text(occupant: GridModel.Occupant, definition: BlockDefinition) -> String:
	if definition.slot_layer == GridModel.SLOT_WALL_MOUNT:
		return definition.display_name
	return "%s\n%d×%d" % [definition.display_name, occupant.size.x, occupant.size.y]


## 是否为带电设备（抽水泵）。
func is_powered_device() -> bool:
	return _is_powered_device


## 当前是否通电（自检与调试用）。
func is_powered() -> bool:
	return _powered


## 切换通电 / 断电表现：断电时换成暗红灰暗样式并标注「断电」。
## 非带电设备不受影响。
func set_powered(powered: bool) -> void:
	if not _is_powered_device:
		return
	_powered = powered
	if _rect == null or _label == null:
		return
	if _powered:
		_rect.color = _base_color
		_label.text = _base_text
	else:
		_rect.color = Color(0.33, 0.13, 0.13, 1.0)
		_label.text = "%s\n断电" % _base_text
