class_name CompanionActor
extends Node2D
## 通用船员实体外壳（零角色硬编码，完全由角色卡 palette / short_tag / art_key 与词条运行态驱动）。
##
## 视觉与层级规范：
## - 本体位于 Z_LAYER.CREW，且场景树中置于 Player 之前（重叠时自机始终居前）；
## - 头顶状态气泡位于 Z_LAYER.BUBBLE。
## - 内聚渲染两类轻量词条状态反馈（绝不污染 core/grid_view.gd）：
##   1) 生效泵增效光环：柔和青蓝微环 + 紧凑动态 `泵+X%` 微标（离开分舱或停电立即消失）；
##   2) 深水打滑硬直态：身体轻微倾斜晃动 + 头顶喜剧气泡 `滑倒!`（硬直结束立即复原）；
## - 同时兼容美术态与 F3 白盒态；绑定 CrewArtLibrary 后按 `<art_key>_<姿势后缀>` 约定自动切换正式立绘，缺图自动回退白盒。

const BODY_Z_INDEX: int = Z_LAYER.CREW
const BUBBLE_Z_INDEX: int = Z_LAYER.BUBBLE
const BODY_RATIO: Vector2 = Vector2(0.68, 0.86)
const REFERENCE_VISUAL_HEIGHT_RATIO: float = 50.0 / 64.0
## 通用视觉缩放倍率范围（与 Player 一致，默认 1.0）。
const VISUAL_SCALE_MULT_MIN: float = 0.5
const VISUAL_SCALE_MULT_MAX: float = 2.0
const BUBBLE_WIDTH: float = 48.0
const BUBBLE_HEIGHT: float = 16.0
const BUBBLE_STACK_STEP: float = 18.0
const AURA_BADGE_OFFSET_Y: float = -30.0
const PROGRESS_HEIGHT: float = 4.0
const AURA_RING_PADDING: float = 4.0
## 泵效光环三套配色：仅按 pump_efficiency 净泵效正负选择（其他分舱光环绝不参与染色）。
## legacy_positive：河城荷取等原 compartment_pump_aura 正增益，完全沿用既有青色光环与微标；
## positive_gold：含 pump_efficiency 分舱光环的净正泵效（如琪露诺进化后 +5%）——青色底/边 + 浅金点缀；
## negative：净负泵效（如琪露诺进化前 -25%）——暗青底 + 琥珀橙边（不用红色，避开破洞/跳闸警报色）。
const PUMP_AURA_RING_BG_LEGACY: Color = Color(0.18, 0.86, 0.96, 0.16)
const PUMP_AURA_RING_BORDER_LEGACY: Color = Color(0.34, 0.96, 1.0, 0.90)
const PUMP_AURA_BADGE_BG_LEGACY: Color = Color(0.04, 0.22, 0.28, 0.92)
const PUMP_AURA_BADGE_BORDER_LEGACY: Color = Color(0.32, 0.94, 0.98, 0.92)
const PUMP_AURA_BADGE_TEXT_LEGACY: Color = Color(0.62, 0.98, 1.0, 1.0)
const PUMP_AURA_RING_BG_NEGATIVE: Color = Color(0.05, 0.17, 0.21, 0.32)
const PUMP_AURA_RING_BORDER_NEGATIVE: Color = Color(1.0, 0.62, 0.16, 0.96)
const PUMP_AURA_BADGE_BG_NEGATIVE: Color = Color(0.05, 0.14, 0.18, 0.94)
const PUMP_AURA_BADGE_BORDER_NEGATIVE: Color = Color(1.0, 0.64, 0.18, 0.96)
const PUMP_AURA_BADGE_TEXT_NEGATIVE: Color = Color(1.0, 0.82, 0.46, 1.0)
const PUMP_AURA_RING_BG_POSITIVE_GOLD: Color = Color(0.16, 0.72, 0.82, 0.18)
const PUMP_AURA_RING_BORDER_POSITIVE_GOLD: Color = Color(0.36, 0.94, 1.0, 0.92)
const PUMP_AURA_BADGE_BG_POSITIVE_GOLD: Color = Color(0.05, 0.20, 0.26, 0.94)
const PUMP_AURA_BADGE_BORDER_GOLD: Color = Color(1.0, 0.90, 0.62, 0.96)
const PUMP_AURA_BADGE_TEXT_GOLD: Color = Color(1.0, 0.93, 0.70, 1.0)
const SLIP_BUBBLE_TEXT: String = "滑倒!"
const SAME_CELL_OFFSET_STEP_PX: float = 14.0
const SAME_CELL_MAX_SPAN_RATIO: float = 0.75

const ACTION_TEXTS: Dictionary = {
	CrewSystem.ACTION_IDLE: "待命",
	CrewSystem.ACTION_MOVING: "赶路",
	CrewSystem.ACTION_REPAIR: "抢修",
	CrewSystem.ACTION_BAIL: "舀水",
	CrewSystem.ACTION_BREAKER: "合闸",
}

var _state: CrewSystem.CompanionState = null
var _cell_size: float = 64.0
var _body_size: Vector2 = Vector2(44.0, 55.0)
var _primary_color: Color = Color("#64A8D8")
var _accent_color: Color = Color("#E8F4FA")
var _short_tag: String = "?"
var _art_key: String = ""
## 该角色原始帧图默认朝向与常规（默认朝右）相反时，flip_h 逻辑取反。
var _invert_flip_h: bool = false
var _visual_scale: float = 1.0
## 数据驱动的通用视觉缩放倍率（默认 1.0，范围 0.5 ~ 2.0）。
var visual_scale_mult: float = 1.0:
	set(value):
		var clamped: float = clampf(value, VISUAL_SCALE_MULT_MIN, VISUAL_SCALE_MULT_MAX)
		if is_equal_approx(visual_scale_mult, clamped):
			return
		visual_scale_mult = clamped
		_on_visual_scale_mult_changed()
var _bubble_visual_lift: float = 0.0
var _whitebox_mode: bool = false

var _visual_pivot: Node2D = null
var _aura_ring: Panel = null
var _body_panel: Panel = null
var _accent_band: ColorRect = null
var _tag_label: Label = null
var _art_holder: Node2D = null
var _art_sprite: Sprite2D = null
var _effective_art_scale: float = 1.0
var _pose_draw_comp: float = 1.0
var _used_height_cache: Dictionary = {}
## 同伴立绘解析器（未绑定时保持白盒外观）。
var _art_library: CrewArtLibrary = null
var _art_pose_key: String = ""
var _art_facing_left: bool = false
var _art_last_x: float = 0.0
## 同格同伴对称水平视觉偏移槽位（严禁影响逻辑网格坐标）。
var _slot_index: int = 0
var _slot_count: int = 1
var _manual_slot_override: bool = false
## 停电惊慌态标记：由场景按水电核心状态驱动，仅影响立绘姿势选择。
var _panic: bool = false
var _hovered: bool = false
var _selected: bool = false
var _bubble_base_y: float = -30.0
var _bubble_stack_level: int = 0

var _bubble_root: Node2D = null
var _bubble_bg: Panel = null
var _bubble_style: StyleBoxFlat = null
var _bubble_label: Label = null
var _aura_badge: Label = null
var _aura_badge_style: StyleBoxFlat = null
var _pump_aura_style: StringName = &"none"
var _aura_ring_bg: Color = PUMP_AURA_RING_BG_LEGACY
var _aura_ring_border: Color = PUMP_AURA_RING_BORDER_LEGACY
var _aura_badge_bg: Color = PUMP_AURA_BADGE_BG_LEGACY
var _aura_badge_border: Color = PUMP_AURA_BADGE_BORDER_LEGACY
var _aura_badge_font: Color = PUMP_AURA_BADGE_TEXT_LEGACY
var _progress_bg: ColorRect = null
var _progress_fill: ColorRect = null


## 绑定角色纯逻辑状态与网格尺寸，按角色卡动态构建外观。
func setup(state: CrewSystem.CompanionState, cell_size: int = 64) -> void:
	_state = state
	_cell_size = float(maxi(cell_size, 16))
	_body_size = Vector2(_cell_size * BODY_RATIO.x, _cell_size * BODY_RATIO.y)
	z_index = BODY_Z_INDEX

	var card: Dictionary = state.card if state != null else {}
	var palette: Dictionary = card.get("palette", CrewCardRegistry.DEFAULT_PALETTE) as Dictionary
	var p_hex: String = str(palette.get("primary", CrewCardRegistry.DEFAULT_PALETTE["primary"]))
	var a_hex: String = str(palette.get("accent", CrewCardRegistry.DEFAULT_PALETTE["accent"]))
	_primary_color = Color(p_hex) if Color.html_is_valid(p_hex) else Color("#64A8D8")
	_accent_color = Color(a_hex) if Color.html_is_valid(a_hex) else Color("#E8F4FA")
	_short_tag = state.short_tag if state != null else "?"
	_art_key = str(card.get("art_key", ""))
	_invert_flip_h = CrewArtLibrary.card_needs_inverted_flip(card)
	var raw_vscale: float = float(card.get("visual_scale", 1.0))
	_visual_scale = raw_vscale if (not is_nan(raw_vscale) and not is_inf(raw_vscale) and raw_vscale > 0.0) else 1.0

	_build_visual()
	sync_from_state()
	_art_last_x = state.world_pos.x if state != null else position.x


func get_card_id() -> StringName:
	return _state.card_id if _state != null else &""


func get_short_tag() -> String:
	return _short_tag


func get_primary_color() -> Color:
	return _primary_color


func get_accent_color() -> Color:
	return _accent_color


func get_art_key() -> String:
	return _art_key


func get_bubble_z_index() -> int:
	return _bubble_root.z_index if _bubble_root != null else BUBBLE_Z_INDEX


func get_bubble_text() -> String:
	return _bubble_label.text if _bubble_label != null else ""


## 头顶状态气泡当前是否显示（空闲且未悬停/未选中时隐藏）。
func is_bubble_visible() -> bool:
	return _bubble_root != null and _bubble_root.visible


## 该同伴当前是否应常驻显示气泡（非空闲、打滑或被打断）。
func wants_bubble() -> bool:
	if _state == null:
		return false
	return _state.is_slip_stunned() or _state.action != CrewSystem.ACTION_IDLE


func get_bubble_stack_level() -> int:
	return _bubble_stack_level


func get_bubble_offset_y() -> float:
	return _bubble_root.position.y if _bubble_root != null else 0.0


## 由场景根据鼠标悬停状态调用；空闲时悬停仍展示“待命”。
func set_hovered(value: bool) -> void:
	if _hovered == value:
		return
	_hovered = value
	sync_from_state()


## 由场景根据 HUD 船员卡选中状态调用。
func set_selected(value: bool) -> void:
	if _selected == value:
		return
	_selected = value
	sync_from_state()


## 多名执行任务的同伴靠近重叠时，由场景分配垂直错位层级（0 = 最靠近头顶）。
func set_bubble_stack_level(level: int) -> void:
	var clamped: int = maxi(level, 0)
	if clamped == _bubble_stack_level:
		return
	_bubble_stack_level = clamped
	if _bubble_root != null:
		_bubble_root.position = Vector2(0.0, _bubble_base_y - float(_bubble_stack_level) * BUBBLE_STACK_STEP)


func is_whitebox_mode() -> bool:
	return _whitebox_mode


func is_pump_aura_feedback_visible() -> bool:
	return _aura_ring != null and _aura_ring.visible and _aura_badge != null and _aura_badge.visible


func get_pump_aura_badge_text() -> String:
	return _aura_badge.text if (_aura_badge != null and _aura_badge.visible) else ""


## 当前泵效光环展示样式（none / legacy_positive / positive_gold / negative；自检用）。
func get_pump_aura_style() -> StringName:
	return _pump_aura_style


func get_pump_aura_ring_bg_color() -> Color:
	return _aura_ring_bg


func get_pump_aura_ring_border_color() -> Color:
	return _aura_ring_border


func get_pump_aura_badge_bg_color() -> Color:
	return _aura_badge_bg


func get_pump_aura_badge_border_color() -> Color:
	return _aura_badge_border


func get_pump_aura_badge_text_color() -> Color:
	return _aura_badge_font


## 按净泵效样式刷新光环/微标配色（不新增粒子、不闪烁、不染全舱）。
func _apply_pump_aura_style(style: StringName) -> void:
	_pump_aura_style = style
	match style:
		&"negative":
			_aura_ring_bg = PUMP_AURA_RING_BG_NEGATIVE
			_aura_ring_border = PUMP_AURA_RING_BORDER_NEGATIVE
			_aura_badge_bg = PUMP_AURA_BADGE_BG_NEGATIVE
			_aura_badge_border = PUMP_AURA_BADGE_BORDER_NEGATIVE
			_aura_badge_font = PUMP_AURA_BADGE_TEXT_NEGATIVE
		&"positive_gold":
			_aura_ring_bg = PUMP_AURA_RING_BG_POSITIVE_GOLD
			_aura_ring_border = PUMP_AURA_RING_BORDER_POSITIVE_GOLD
			_aura_badge_bg = PUMP_AURA_BADGE_BG_POSITIVE_GOLD
			_aura_badge_border = PUMP_AURA_BADGE_BORDER_GOLD
			_aura_badge_font = PUMP_AURA_BADGE_TEXT_GOLD
		_:
			_aura_ring_bg = PUMP_AURA_RING_BG_LEGACY
			_aura_ring_border = PUMP_AURA_RING_BORDER_LEGACY
			_aura_badge_bg = PUMP_AURA_BADGE_BG_LEGACY
			_aura_badge_border = PUMP_AURA_BADGE_BORDER_LEGACY
			_aura_badge_font = PUMP_AURA_BADGE_TEXT_LEGACY
	if _aura_badge_style != null:
		_aura_badge_style.bg_color = _aura_badge_bg
		_aura_badge_style.border_color = _aura_badge_border
	if _aura_badge != null:
		_aura_badge.add_theme_color_override("font_color", _aura_badge_font)
	if _aura_ring != null:
		_refresh_visual_style()


func is_slip_stun_feedback_active() -> bool:
	return _state != null and _state.is_slip_stunned() and get_bubble_text() == SLIP_BUBBLE_TEXT


func get_body_tilt_degrees() -> float:
	return _visual_pivot.rotation_degrees if _visual_pivot != null else 0.0


## 切换 F3 白盒模式：白盒模式下隐藏立绘槽位并切为简洁纯色方框 + 首字标识，同时完整保留词条反馈可读性。
func set_whitebox_mode(whitebox: bool) -> void:
	_whitebox_mode = whitebox
	_refresh_visual_style()
	sync_from_state()


## 绑定外部立绘贴图（M3 美术接入槽位）。
func set_art_texture(texture: Texture2D) -> void:
	if _art_sprite == null:
		return
	_art_sprite.texture = texture
	_apply_art_layout()
	_refresh_visual_style()


## 绑定同伴立绘解析器（美术接入）：按 `<art_key>_<姿势后缀>` 约定自动切换立绘，缺图自动回退白盒。
func bind_art_library(library: CrewArtLibrary) -> void:
	_art_library = library
	_art_pose_key = ""
	_apply_art_pose()


## 由场景按水电核心状态标记“停电惊慌态”，仅影响立绘姿势选择，不改动任何逻辑状态。
func set_panic(panic: bool) -> void:
	if _panic == panic:
		return
	_panic = panic
	_apply_art_pose()


## 当前选中的立绘条目键（无贴图时为空串；自检与调试用）。
func get_art_pose_key() -> String:
	return _art_pose_key


## 当前是否真的在显示立绘贴图（自检与调试用）。
func is_art_shown() -> bool:
	return _art_sprite != null and _art_sprite.texture != null and _art_sprite.visible


func get_visual_scale() -> float:
	return _visual_scale


## 头顶气泡 / 台词需要额外抬升的像素（随 visual_scale_mult 放大自动上移，不挡脸）。
func get_overhead_bubble_lift() -> float:
	return _bubble_visual_lift


func _on_visual_scale_mult_changed() -> void:
	_apply_art_layout()
	_update_bubble_base()
	if _state != null:
		sync_from_state()


func _update_bubble_base() -> void:
	_bubble_visual_lift = maxf(0.0, (visual_scale_mult - 1.0) * _cell_size * REFERENCE_VISUAL_HEIGHT_RATIO * _visual_scale)
	_bubble_base_y = -_body_size.y * 0.5 - BUBBLE_HEIGHT - 6.0 - _bubble_visual_lift
	if _bubble_root != null:
		_bubble_root.position = Vector2(0.0, _bubble_base_y - float(_bubble_stack_level) * BUBBLE_STACK_STEP)


func get_effective_art_scale() -> float:
	return _effective_art_scale


func get_pose_draw_compensation() -> float:
	return _pose_draw_comp


func get_rendered_character_height() -> float:
	if _art_sprite == null or _art_sprite.texture == null:
		return 0.0
	var used_h: float = _measure_texture_used_height(_art_sprite.texture)
	return used_h * _art_sprite.scale.y * _effective_art_scale


func get_aura_badge_rect() -> Rect2:
	if _aura_badge == null:
		return Rect2()
	return Rect2(_aura_badge.position, _aura_badge.size)


func get_status_bubble_rect() -> Rect2:
	if _bubble_bg == null:
		return Rect2()
	return Rect2(_bubble_bg.position, _bubble_bg.size)


## 由 CrewSystem/场景设置同格视觉槽位（仅作用于渲染水平偏移，严禁修改逻辑网格）。
func set_same_cell_slot(slot_index: int, slot_count: int) -> void:
	_slot_count = maxi(slot_count, 1)
	_slot_index = clampi(slot_index, 0, _slot_count - 1)
	var matches_state: bool = _state != null \
		and _slot_index == clampi(_state.same_cell_slot_index, 0, maxi(_state.same_cell_slot_count, 1) - 1) \
		and _slot_count == maxi(_state.same_cell_slot_count, 1)
	_manual_slot_override = not matches_state
	if _state != null:
		position = _state.world_pos + Vector2(_compute_same_cell_offset_x(), 0.0)


func get_same_cell_slot_index() -> int:
	return _slot_index


func get_same_cell_slot_count() -> int:
	return _slot_count


func get_same_cell_offset_x() -> float:
	return _compute_same_cell_offset_x()


func _compute_same_cell_offset_x() -> float:
	if _slot_count <= 1:
		return 0.0
	var span_limit: float = maxf(_cell_size * SAME_CELL_MAX_SPAN_RATIO, 0.0)
	var step: float = SAME_CELL_OFFSET_STEP_PX
	var raw_span: float = float(_slot_count - 1) * step
	if raw_span > span_limit and _slot_count > 1:
		step = span_limit / float(_slot_count - 1)
	var centered: float = float(_slot_index) - float(_slot_count - 1) * 0.5
	var max_half: float = span_limit * 0.5
	return clampf(centered * step, -max_half, max_half)


## 鼠标悬停身体时临时显示空闲气泡（不改变任何逻辑状态）。
func _process(_delta: float) -> void:
	if _state == null or _bubble_root == null or not is_inside_tree():
		return
	var local_mouse: Vector2 = global_transform.affine_inverse() * get_global_mouse_position()
	var hovered: bool = absf(local_mouse.x) <= _body_size.x * 0.55 \
		and local_mouse.y >= -_body_size.y * 0.70 \
		and local_mouse.y <= _body_size.y * 0.55
	if hovered != _hovered:
		set_hovered(hovered)


## 从 CrewSystem.CompanionState 同步位置、词条微环/微标、打滑硬直喜剧表现与头顶状态气泡。
func sync_from_state() -> void:
	if _state == null:
		return
	if not _manual_slot_override:
		_slot_count = maxi(_state.same_cell_slot_count, 1)
		_slot_index = clampi(_state.same_cell_slot_index, 0, _slot_count - 1)
	position = _state.world_pos + Vector2(_compute_same_cell_offset_x(), 0.0)
	_apply_art_pose()
	_update_art_facing()

	# 1) 泵效激活态反馈（按净 pump_efficiency 决定样式与正负微标；环/微标显隐逻辑不变）
	var aura_active: bool = _state.is_pump_aura_active()
	_apply_pump_aura_style(_state.get_pump_aura_style() if aura_active else &"none")
	if _aura_ring != null:
		_aura_ring.visible = aura_active
	if _aura_badge != null:
		_aura_badge.visible = aura_active
		if aura_active:
			var pct: int = roundi(_state.get_active_pump_aura_bonus() * 100.0)
			var sign_prefix: String = "+" if pct >= 0 else ""
			_aura_badge.text = "泵%s%d%%" % [sign_prefix, pct]

	# 2) 深水打滑硬直态反馈（确定性轻微倾斜晃动 + `滑倒!` 喜剧气泡，零 RNG）
	var stunned: bool = _state.is_slip_stunned()
	if _visual_pivot != null:
		if stunned:
			var rem: float = _state.get_slip_stun_remaining()
			_visual_pivot.rotation_degrees = -16.0 + sin(rem * 36.0) * 4.0
		else:
			_visual_pivot.rotation_degrees = 0.0

	if _bubble_style != null:
		if stunned:
			_bubble_style.bg_color = Color(0.38, 0.14, 0.05, 0.94)
			_bubble_style.border_color = Color(1.0, 0.78, 0.24, 0.98)
		else:
			_bubble_style.bg_color = Color(0.07, 0.09, 0.14, 0.88)
			_bubble_style.border_color = _accent_color

	var bubble_text: String = SLIP_BUBBLE_TEXT if stunned else str(ACTION_TEXTS.get(_state.action, "待命"))
	if _bubble_label != null:
		_bubble_label.text = bubble_text
		_bubble_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.92, 0.56, 1.0) if stunned else Color(0.96, 0.98, 1.0, 1.0)
		)
	# 空闲/待命默认隐藏；悬停、选中、打滑或执行主动任务时显示。
	var show_bubble: bool = stunned or _state.action != CrewSystem.ACTION_IDLE or _hovered or _selected
	if _bubble_root != null:
		_bubble_root.visible = show_bubble
		_bubble_root.position = Vector2(0.0, _bubble_base_y - float(_bubble_stack_level) * BUBBLE_STACK_STEP)

	var show_progress: bool = (not stunned) and (
		_state.action == CrewSystem.ACTION_REPAIR \
		or _state.action == CrewSystem.ACTION_BREAKER \
		or _state.action == CrewSystem.ACTION_BAIL
	)
	if _progress_bg != null:
		_progress_bg.visible = show_progress and show_bubble
	if _progress_fill != null and show_progress:
		var ratio: float = clampf(_state.action_progress, 0.0, 1.0)
		_progress_fill.size.x = (BUBBLE_WIDTH - 4.0) * ratio
		match _state.action:
			CrewSystem.ACTION_REPAIR:
				_progress_fill.color = Color(0.98, 0.78, 0.28, 0.96)
			CrewSystem.ACTION_BREAKER:
				_progress_fill.color = Color(1.0, 0.48, 0.24, 0.96)
			_:
				_progress_fill.color = Color(0.38, 0.88, 1.0, 0.96)


func _build_visual() -> void:
	for child: Node in get_children():
		child.queue_free()

	var half: Vector2 = _body_size * 0.5

	_visual_pivot = Node2D.new()
	_visual_pivot.name = "BodyPivot"
	add_child(_visual_pivot)

	_aura_ring = Panel.new()
	_aura_ring.name = "PumpAuraRing"
	_aura_ring.position = -half - Vector2(AURA_RING_PADDING, AURA_RING_PADDING)
	_aura_ring.size = _body_size + Vector2(AURA_RING_PADDING * 2.0, AURA_RING_PADDING * 2.0)
	_aura_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aura_ring.visible = false
	_visual_pivot.add_child(_aura_ring)

	_body_panel = Panel.new()
	_body_panel.name = "BodyPanel"
	_body_panel.position = -half
	_body_panel.size = _body_size
	_body_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual_pivot.add_child(_body_panel)

	_accent_band = ColorRect.new()
	_accent_band.name = "AccentBand"
	_accent_band.position = Vector2(-half.x + 2.0, -half.y + 2.0)
	_accent_band.size = Vector2(_body_size.x - 4.0, 7.0)
	_accent_band.color = _accent_color
	_accent_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual_pivot.add_child(_accent_band)

	_art_holder = Node2D.new()
	_art_holder.name = "ArtScaleHolder"
	_visual_pivot.add_child(_art_holder)

	_art_sprite = Sprite2D.new()
	_art_sprite.name = "ArtSlot"
	_art_sprite.visible = false
	_art_holder.add_child(_art_sprite)

	_tag_label = Label.new()
	_tag_label.name = "ShortTag"
	_tag_label.text = _short_tag
	_tag_label.position = -half
	_tag_label.size = _body_size
	_tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tag_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_label.add_theme_font_size_override("font_size", 15)
	_tag_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	_tag_label.add_theme_color_override("font_outline_color", Color(0.06, 0.07, 0.10, 0.92))
	_tag_label.add_theme_constant_override("outline_size", 3)
	_visual_pivot.add_child(_tag_label)

	# 头顶状态气泡：绝对 Z = 22（高于积水 17、停电遮罩 16、角色 20，低于水位标签 32 与合闸条 35）。
	_bubble_root = Node2D.new()
	_bubble_root.name = "StatusBubble"
	_bubble_root.z_as_relative = false
	_bubble_root.z_index = BUBBLE_Z_INDEX
	_bubble_base_y = -half.y - BUBBLE_HEIGHT - 6.0
	_bubble_root.position = Vector2(0.0, _bubble_base_y)
	add_child(_bubble_root)
	_update_bubble_base()

	_bubble_bg = Panel.new()
	_bubble_bg.position = Vector2(-BUBBLE_WIDTH * 0.5, 0.0)
	_bubble_bg.size = Vector2(BUBBLE_WIDTH, BUBBLE_HEIGHT)
	_bubble_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_style = StyleBoxFlat.new()
	_bubble_style.bg_color = Color(0.07, 0.09, 0.14, 0.88)
	_bubble_style.border_color = _accent_color
	_bubble_style.set_border_width_all(1)
	_bubble_style.set_corner_radius_all(5)
	_bubble_bg.add_theme_stylebox_override("panel", _bubble_style)
	_bubble_root.add_child(_bubble_bg)

	_bubble_label = Label.new()
	_bubble_label.text = "待命"
	_bubble_label.position = Vector2(-BUBBLE_WIDTH * 0.5, 0.0)
	_bubble_label.size = Vector2(BUBBLE_WIDTH, BUBBLE_HEIGHT)
	_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bubble_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_label.add_theme_font_size_override("font_size", 10)
	_bubble_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))
	_bubble_root.add_child(_bubble_label)

	_aura_badge = Label.new()
	_aura_badge.name = "PumpAuraBadge"
	_aura_badge.text = "泵+25%"
	_aura_badge.position = Vector2(-BUBBLE_WIDTH * 0.5, AURA_BADGE_OFFSET_Y)
	_aura_badge.size = Vector2(BUBBLE_WIDTH, 14.0)
	_aura_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aura_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_aura_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aura_badge.add_theme_font_size_override("font_size", 9)
	_aura_badge.add_theme_color_override("font_color", Color(0.62, 0.98, 1.0, 1.0))
	_aura_badge_style = StyleBoxFlat.new()
	_aura_badge_style.bg_color = _aura_badge_bg
	_aura_badge_style.border_color = _aura_badge_border
	_aura_badge_style.set_border_width_all(1)
	_aura_badge_style.set_corner_radius_all(4)
	_aura_badge_style.content_margin_left = 3.0
	_aura_badge_style.content_margin_right = 3.0
	_aura_badge_style.content_margin_top = 0.0
	_aura_badge_style.content_margin_bottom = 0.0
	_aura_badge.add_theme_stylebox_override("normal", _aura_badge_style)
	_aura_badge.visible = false
	_bubble_root.add_child(_aura_badge)

	_progress_bg = ColorRect.new()
	_progress_bg.position = Vector2(-BUBBLE_WIDTH * 0.5 + 2.0, BUBBLE_HEIGHT + 1.0)
	_progress_bg.size = Vector2(BUBBLE_WIDTH - 4.0, PROGRESS_HEIGHT)
	_progress_bg.color = Color(0.08, 0.10, 0.14, 0.90)
	_progress_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_bg.visible = false
	_bubble_root.add_child(_progress_bg)

	_progress_fill = ColorRect.new()
	_progress_fill.position = Vector2.ZERO
	_progress_fill.size = Vector2(0.0, PROGRESS_HEIGHT)
	_progress_fill.color = Color(0.98, 0.78, 0.28, 0.96)
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress_bg.add_child(_progress_fill)

	_refresh_visual_style()


func _refresh_visual_style() -> void:
	var has_art: bool = _art_sprite != null and _art_sprite.texture != null and not _whitebox_mode
	if _art_sprite != null:
		_art_sprite.visible = has_art
	if _aura_ring != null:
		var ring_style: StyleBoxFlat = StyleBoxFlat.new()
		ring_style.bg_color = _aura_ring_bg
		ring_style.border_color = _aura_ring_border
		ring_style.set_border_width_all(2)
		ring_style.set_corner_radius_all(0 if _whitebox_mode else 8)
		_aura_ring.add_theme_stylebox_override("panel", ring_style)
	if _body_panel != null:
		_body_panel.visible = not has_art
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = _primary_color
		style.border_color = Color(0.95, 0.95, 0.98, 0.92) if _whitebox_mode else _accent_color
		style.set_border_width_all(2)
		style.set_corner_radius_all(0 if _whitebox_mode else 6)
		_body_panel.add_theme_stylebox_override("panel", style)
	if _accent_band != null:
		_accent_band.visible = not has_art and not _whitebox_mode
	if _tag_label != null:
		_tag_label.visible = not has_art


## 当前状态该用哪张立绘：按优先级给出姿势后缀候选，缺图时依次降级。
func _pose_candidates() -> Array[String]:
	if _state == null:
		return ["idle"]
	if _state.is_slip_stunned():
		return ["slip", "panic", "idle"]
	var action: StringName = _state.action
	if action == CrewSystem.ACTION_BAIL:
		return ["bail", "work", "idle"]
	if action == CrewSystem.ACTION_REPAIR or action == CrewSystem.ACTION_BREAKER:
		return ["work", "bail", "idle"]
	if _panic or (_state.trait_runtime != null and _state.trait_runtime.is_water_phobia_active):
		return ["panic", "walk", "idle"]
	if action == CrewSystem.ACTION_MOVING:
		return ["walk", "idle"]
	return ["idle"]


## 按约定解析当前该用的清单条目键；未绑定解析器或缺图返回空串（回退白盒）。
func _resolve_pose_key() -> String:
	if _art_library == null or _art_key == "":
		return ""
	for suffix: String in _pose_candidates():
		var prefix := str(_state.card.get("form_art_key", "")) if _state != null else ""
		if prefix != "" and _art_library.has_entry(prefix + "_" + suffix):
			return prefix + "_" + suffix
		var key: String = "%s_%s" % [_art_key, suffix]
		if _art_library.has_entry(key):
			return key
		var alternate: String = {"walk": "run", "work": "hammer"}.get(suffix, "")
		if not alternate.is_empty() and _art_library.has_entry(_art_key + "_" + alternate):
			return _art_key + "_" + alternate
	return ""


## 按当前状态刷新立绘贴图（仅在姿势变化时换图，避免每帧重复取图）。
func _apply_art_pose() -> void:
	if _art_sprite == null or _art_library == null:
		return
	var key: String = _resolve_pose_key()
	if key == _art_pose_key:
		return
	_art_pose_key = key
	set_art_texture(_art_library.get_texture(key) if key != "" else null)


## 立绘按清单缩放、有效非透明高度归一化与角色卡 visual_scale 共同对齐到白盒身体底边中心。
func _apply_art_layout() -> void:
	if _art_sprite == null or _art_sprite.texture == null:
		return
	var art_scale: Vector2 = Vector2.ONE
	_pose_draw_comp = 1.0
	if _art_library != null and _art_pose_key != "":
		art_scale = _art_library.get_scale(_art_pose_key)
		_pose_draw_comp = _art_library.get_pose_body_compensation(_art_pose_key, _art_key)
	var draw_scale: Vector2 = art_scale * _pose_draw_comp
	_art_sprite.centered = false
	_art_sprite.scale = draw_scale
	var art_size: Vector2 = _art_sprite.texture.get_size() * draw_scale
	_art_sprite.position = Vector2(0.0, _body_size.y * 0.5) - Vector2(art_size.x * 0.5, art_size.y)
	_effective_art_scale = _compute_effective_visual_scale(_art_sprite.texture, art_scale)
	if _art_holder != null:
		_art_holder.scale = Vector2(_effective_art_scale, _effective_art_scale)
		_art_holder.position = Vector2(0.0, _body_size.y * 0.5 * (1.0 - _effective_art_scale))


func _compute_effective_visual_scale(texture: Texture2D, manifest_scale: Vector2) -> float:
	var ref_tex: Texture2D = texture
	var ref_scale_y: float = manifest_scale.y
	if _art_library != null and _art_key != "":
		var idle_key: String = "%s_idle" % _art_key
		if _art_library.has_entry(idle_key):
			var idle_tex: Texture2D = _art_library.get_texture(idle_key)
			if idle_tex != null:
				ref_tex = idle_tex
				ref_scale_y = _art_library.get_scale(idle_key).y
	var used_h: float = _measure_texture_used_height(ref_tex)
	var rendered_ref_h: float = used_h * ref_scale_y
	var target_h: float = _cell_size * REFERENCE_VISUAL_HEIGHT_RATIO
	var norm: float = target_h / rendered_ref_h if rendered_ref_h > 0.0 else 1.0
	return norm * _visual_scale * visual_scale_mult


func _measure_texture_used_height(texture: Texture2D) -> float:
	if texture == null:
		return 0.0
	var cache_key: Variant = texture.resource_path if not texture.resource_path.is_empty() else texture.get_instance_id()
	if _used_height_cache.has(cache_key):
		return float(_used_height_cache[cache_key])
	var used_h: float = float(texture.get_size().y)
	var img: Image = texture.get_image()
	if img != null:
		var used_rect: Rect2i = img.get_used_rect()
		if used_rect.size.y > 0:
			used_h = float(used_rect.size.y)
	_used_height_cache[cache_key] = used_h
	return used_h


## 按水平位移方向镜像立绘（锚点不变，只镜像贴图本身；忽略同格视觉槽位微调）。
func _update_art_facing() -> void:
	var logic_x: float = _state.world_pos.x if _state != null else position.x
	var delta_x: float = logic_x - _art_last_x
	if absf(delta_x) > 0.01:
		_art_facing_left = delta_x < 0.0
	_art_last_x = logic_x
	if _art_sprite != null:
		# 朝左移动 = true；若原始帧图默认朝左，则整体取反，保证左行朝左、右行朝右。
		_art_sprite.flip_h = _art_facing_left != _invert_flip_h
