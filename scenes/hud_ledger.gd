extends Control

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## 第 10C 棒：HUD 透明「船况数值账本」（7 组 28 行）。
## 严格遵循 docs/overnight_audit_9c_10_balance.md §4.8，只“读”不“算”，不引入任何新结算。
## - 默认折叠收起，折叠态绝不每帧查询 ModifierStack；
## - 展开态使用独立浮层 PanelContainer + ScrollContainer，在 1280x720 与 768x640 下均不溢出视口；
## - 展开态通过脏标记或 >=0.25s 低频节流刷新；
## - 按 Esc 或再次点击入口可收起（仅展开态拦截 Esc，不与系统菜单/图鉴冲突）；
## - 所有指标数值/修正来源明细复用 UkiyoRichLabel 语义上色。

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const SpatialRulesScript = preload("res://core/artwork_spatial_rules.gd")
const CrewInfoText = preload("res://core/crew_info_text.gd")

const REFRESH_INTERVAL_SEC: float = 0.25
const LEDGER_MARGIN_LEFT: float = 44.0
const LEDGER_MARGIN_TOP: float = 42.0
const LEDGER_MARGIN_RIGHT: float = 42.0
const LEDGER_MARGIN_BOTTOM: float = 42.0
const GROUP_COUNT: int = 7
const ROW_COUNT: int = 28

signal expanded_changed(expanded: bool)

const SCRAP_COST_MULT_MIN: float = 0.5
const SCRAP_GAIN_MULT_MAX: float = 2.0
const SCRAP_DAILY_BONUS_MAX: float = 12.0

var _host: Node = null
var _expanded: bool = false
var _dirty: bool = true
var _refresh_accum: float = 0.0
var _toggle_button: Button = null
var _hull_tier_btn: Button = null
var _panel: PanelContainer = null
var _scroll: ScrollContainer = null
var _content_box: VBoxContainer = null
var _cached_rows: Array[Dictionary] = []
var _last_viewport_size: Vector2 = Vector2.ZERO
var _last_toggle_top: float = -1.0
var _night_reward_cache: Dictionary = {}
var _spatial_rules_cfg: RefCounted = null
var _host_suppressed: bool = false


func _init() -> void:
	name = "HudLedger"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	_toggle_button = Button.new()
	_toggle_button.name = "LedgerToggleButton"
	_toggle_button.text = "账本"
	_toggle_button.tooltip_text = "展开/收起船况数值账本（7 组 28 行）"
	_toggle_button.focus_mode = Control.FOCUS_NONE
	_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_toggle_button.theme_type_variation = &"CaptionButton"
	_toggle_button.position = Vector2(8.0, 58.0)
	_toggle_button.custom_minimum_size = Vector2(76.0, 26.0)
	_toggle_button.size = Vector2(76.0, 26.0)
	UkiyoThemePack.apply_wood_button(_toggle_button, 18.0, 3.0)
	_toggle_button.pressed.connect(toggle_expanded)
	_toggle_button.z_index = 81
	add_child(_toggle_button)

	_panel = PanelContainer.new()
	_panel.name = "LedgerPanel"
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.z_index = 80
	_panel.clip_contents = true
	UkiyoThemePack.apply_cedar_panel(
		_panel,
		Vector4(LEDGER_MARGIN_LEFT, LEDGER_MARGIN_TOP, LEDGER_MARGIN_RIGHT, LEDGER_MARGIN_BOTTOM),
		UkiyoThemePack.CEDAR_SAFE_MARGIN
	)
	_spatial_rules_cfg = null
	add_child(_panel)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.name = "LedgerOuterBox"
	outer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(outer_vbox)

	var header := HBoxContainer.new()
	header.name = "LedgerHeader"
	header.add_theme_constant_override("separation", 8)
	outer_vbox.add_child(header)

	var title := Label.new()
	title.name = "LedgerTitle"
	title.text = "船况数值账本"
	title.theme_type_variation = &"SubheadingLabel"
	title.add_theme_font_size_override("font_size", 18)
	UkiyoThemePack.apply_dark_label(title, UkiyoThemePack.GOLD_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	_hull_tier_btn = Button.new()
	_hull_tier_btn.name = "LedgerHullTierButton"
	_hull_tier_btn.text = "船体外观：漂流破木筏"
	_hull_tier_btn.tooltip_text = "点击在已解锁的船体外观之间自由切换"
	_hull_tier_btn.focus_mode = Control.FOCUS_NONE
	_hull_tier_btn.theme_type_variation = &"CaptionButton"
	_hull_tier_btn.visible = false
	UkiyoThemePack.apply_wood_button(_hull_tier_btn, 12.0, 3.0)
	_hull_tier_btn.pressed.connect(_on_hull_tier_button_pressed)
	header.add_child(_hull_tier_btn)

	var close_btn := Button.new()
	close_btn.name = "LedgerCloseButton"
	close_btn.text = "收起"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.theme_type_variation = &"CaptionButton"
	UkiyoThemePack.apply_wood_button(close_btn, 14.0, 3.0)
	UkiyoThemePack.attach_keycap(close_btn, "Esc", "right", 6.0)
	close_btn.pressed.connect(set_expanded.bind(false))
	header.add_child(close_btn)

	var header_rule := ColorRect.new()
	header_rule.name = "LedgerHeaderRule"
	header_rule.custom_minimum_size = Vector2(0.0, 2.0)
	header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_rule.color = Color(0.725, 0.569, 0.290, 0.78)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_vbox.add_child(header_rule)

	_scroll = ScrollContainer.new()
	_scroll.name = "LedgerScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.clip_contents = true
	outer_vbox.add_child(_scroll)

	_content_box = VBoxContainer.new()
	_content_box.name = "LedgerContent"
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.clip_contents = true
	_content_box.add_theme_constant_override("separation", 5)
	_scroll.add_child(_content_box)


func setup(host: Node) -> void:
	_host = host
	_layout_panel()
	_connect_dirty_signals()
	if _host != null:
		var art_sys: Variant = _host.get("_artworks")
		if art_sys != null:
			if not art_sys.mounts_changed.is_connected(mark_dirty):
				art_sys.mounts_changed.connect(mark_dirty)
			if not art_sys.spatial_state_changed.is_connected(mark_dirty):
				art_sys.spatial_state_changed.connect(mark_dirty)
	mark_dirty()


const DIRTY_SIGNAL_NAMES: Array[String] = [
	"grid_changed", "phase_changed", "night_started", "day_started",
	"scrap_changed", "spirit_jade_changed", "hull_changed",
	"companion_recruited", "compartment_topology_changed", "flood_updated",
]


func _connect_dirty_signals() -> void:
	for sig_name: String in DIRTY_SIGNAL_NAMES:
		if EventBus.has_signal(sig_name):
			var sig: Signal = EventBus.get(sig_name)
			if not sig.is_connected(mark_dirty):
				sig.connect(mark_dirty)


func _exit_tree() -> void:
	for sig_name: String in DIRTY_SIGNAL_NAMES:
		if EventBus.has_signal(sig_name):
			var sig: Signal = EventBus.get(sig_name)
			if sig.is_connected(mark_dirty):
				sig.disconnect(mark_dirty)


func mark_dirty(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> void:
	_dirty = true


func is_expanded() -> bool:
	return _expanded


func get_toggle_button() -> Button:
	return _toggle_button


func get_panel() -> PanelContainer:
	return _panel


func get_hull_tier_button() -> Button:
	return _hull_tier_btn


func sync_hull_tier_button() -> void:
	if _hull_tier_btn == null:
		return
	if _host == null:
		_hull_tier_btn.visible = false
		return
	var view: Variant = _host.get("_view")
	if view == null or not view.has_method("get_hull_tier_system"):
		_hull_tier_btn.visible = false
		return
	var tier_sys: HullTierSystem = view.call("get_hull_tier_system") as HullTierSystem
	if tier_sys == null or tier_sys.unlocked_tier_index < 2:
		_hull_tier_btn.visible = false
		return
	var visual_id: String = tier_sys.get_visual_tier_id()
	var tier_info: Dictionary = tier_sys.get_tier(visual_id)
	var tier_name: String = str(tier_info.get("name", visual_id))
	_hull_tier_btn.text = "船体外观：%s" % tier_name
	_hull_tier_btn.visible = true


func _on_hull_tier_button_pressed() -> void:
	if _host != null and _host.has_method("cycle_hull_visual_tier"):
		_host.call("cycle_hull_visual_tier")
	sync_hull_tier_button()


func get_cached_rows() -> Array[Dictionary]:
	return _cached_rows


func toggle_expanded() -> void:
	if _host_suppressed or not visible:
		return
	set_expanded(not _expanded)


func is_host_suppressed() -> bool:
	return _host_suppressed


func set_host_suppressed(suppressed: bool) -> void:
	if _host_suppressed == suppressed and (not suppressed or (not visible and not _expanded)):
		return
	_host_suppressed = suppressed
	if suppressed:
		set_expanded(false)
		visible = false
		if _toggle_button != null:
			_toggle_button.disabled = true
			_toggle_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_toggle_button.release_focus()
		if _panel != null:
			_panel.visible = false
		if get_viewport() != null:
			get_viewport().gui_release_focus()
	else:
		visible = true
		set_expanded(false)
		if _toggle_button != null:
			_toggle_button.visible = true
			_toggle_button.disabled = false
			_toggle_button.mouse_filter = Control.MOUSE_FILTER_STOP
			_toggle_button.text = "账本"
		_layout_panel()


func set_expanded(expanded: bool) -> void:
	if expanded and (_host_suppressed or not visible):
		expanded = false
	if _expanded == expanded:
		if not expanded and _panel != null and _panel.visible:
			_panel.visible = false
		return
	_expanded = expanded
	_panel.visible = _expanded
	_toggle_button.text = "收起" if _expanded else "账本"
	if _expanded:
		_layout_panel()
		_refresh_accum = 0.0
		_dirty = true
		refresh_now()
	expanded_changed.emit(_expanded)


func _compute_safe_toggle_top() -> float:
	var base_top: float = 58.0
	var hud: Node = get_parent()
	if hud == null:
		return base_top
	if hud.has_method("get_total_height"):
		base_top = float(hud.call("get_total_height")) + 2.0
	var alert_node: Control = hud.get_node_or_null("AlertBanner") as Control
	if alert_node != null and alert_node.is_visible_in_tree():
		var ar: Rect2 = alert_node.get_global_rect()
		if ar.size.y > 0.0:
			base_top = maxf(base_top, ar.end.y + 6.0)
	var warn_node: Control = hud.get_node_or_null("WeatherWarningBanner") as Control
	if warn_node != null and warn_node.is_visible_in_tree():
		var wnr: Rect2 = warn_node.get_global_rect()
		if wnr.size.y > 0.0:
			base_top = maxf(base_top, wnr.end.y + 6.0)
	var weather_rect := Rect2()
	if hud.has_method("is_weather_label_visible") and hud.has_method("get_weather_label_rect"):
		if bool(hud.call("is_weather_label_visible")):
			weather_rect = hud.call("get_weather_label_rect")
	else:
		var weather_node: Control = hud.get_node_or_null("WeatherForecastLabel") as Control
		if weather_node != null and weather_node.is_visible_in_tree():
			weather_rect = weather_node.get_global_rect()
	if weather_rect.size.y > 0.0:
		base_top = maxf(base_top, weather_rect.end.y + 6.0)
	return base_top


func sync_toggle_layout() -> void:
	if _toggle_button == null:
		return
	_layout_panel()


func _notify_toggle_layout_changed() -> void:
	var hud: Node = get_parent()
	if hud != null and hud.has_method("on_ledger_toggle_layout_changed"):
		hud.call("on_ledger_toggle_layout_changed")


func _sync_toggle_position() -> float:
	var target_top: float = _compute_safe_toggle_top()
	var moved := false
	if _toggle_button != null and (absf(target_top - _last_toggle_top) > 0.5 or absf(_toggle_button.position.y - target_top) > 0.5):
		_last_toggle_top = target_top
		_toggle_button.position = Vector2(8.0, target_top)
		moved = true
	if moved:
		_notify_toggle_layout_changed()
	return target_top


func _process(delta: float) -> void:
	if not visible:
		return
	var vp_size := get_viewport_rect().size
	var target_top: float = _compute_safe_toggle_top()
	if absf(target_top - _last_toggle_top) > 0.5 or vp_size != _last_viewport_size:
		_layout_panel()
	# 折叠态严禁每帧查询 ModifierStack！
	if not _expanded:
		return
	_refresh_accum += delta
	if _dirty and _refresh_accum >= REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		refresh_now()


func _unhandled_input(event: InputEvent) -> void:
	if not _expanded or not visible or _host_suppressed:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		set_expanded(false)
		get_viewport().set_input_as_handled()


func _layout_panel() -> void:
	var vp_size := get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	_last_viewport_size = vp_size
	var toggle_top: float = _sync_toggle_position()
	var toggle_h: float = _toggle_button.size.y if _toggle_button != null else 24.0
	var left: float = 8.0
	var top: float = toggle_top + toggle_h + 4.0
	var max_w: float = minf(680.0, vp_size.x - left * 2.0)
	var bottom_reserve: float = 52.0
	var max_h: float = maxf(220.0, vp_size.y - top - bottom_reserve)
	var inner_w: float = maxf(200.0, max_w - (LEDGER_MARGIN_LEFT + LEDGER_MARGIN_RIGHT))
	var inner_h: float = maxf(100.0, max_h - (LEDGER_MARGIN_TOP + LEDGER_MARGIN_BOTTOM) - 54.0)
	_panel.position = Vector2(left, top)
	_panel.custom_minimum_size = Vector2(max_w, 0.0)
	_panel.size = Vector2(max_w, max_h)
	_scroll.custom_minimum_size = Vector2(inner_w, inner_h)


func _format_modifier_entries(stack: ModifierStack, key: StringName, base_val: float, effective_val: float, clamp_note: String = "") -> String:
	if stack == null:
		return "基础值 %.2f（无修饰栈）%s" % [base_val, clamp_note]
	var rows: Array[Dictionary] = stack.entries_for(key)
	if rows.is_empty():
		return "基础值 %.2f（无外部修正）%s" % [base_val, clamp_note]
	var parts := PackedStringArray()
	for entry: Dictionary in rows:
		var src: String = str(entry.get("source_id", ""))
		var src_label: String = _display_source_name(src)
		var op: int = int(entry.get("op", ModifierStack.Op.ADD))
		var val: float = float(entry.get("value", 0.0))
		var prio: int = int(entry.get("priority", 0))
		var op_str: String = ""
		if op == ModifierStack.Op.ADD:
			op_str = "%+.2f" % val
		elif op == ModifierStack.Op.MULT:
			var pct: float = val * 100.0
			op_str = ("%+.0f%%" % roundf(pct)) if absf(pct - roundf(pct)) <= 0.05 else ("%+.1f%%" % pct)
		else:
			op_str = "固定为 %.2f（优先级 %d）" % [val, prio]
		parts.append("%s %s" % [src_label, op_str])
	return "基础 %.2f -> %.2f | 来源：%s%s" % [base_val, effective_val, "；".join(parts), clamp_note]


func _display_source_name(source: String) -> String:
	var src: String = source.strip_edges()
	if src.is_empty():
		return ""
	if src.begins_with("ship_physics:support_shortfall"):
		return "结构欠支"
	if src.begins_with("furniture:"):
		var parts: PackedStringArray = src.split(":")
		var block_id: String = parts[2] if parts.size() >= 3 else ""
		var furniture_name: String = _block_display_name(block_id)
		return furniture_name if not furniture_name.is_empty() else "家具"
	if src.begins_with("synergy:__cap__:"):
		return "羁绊上限封顶"
	if src.begins_with("synergy:"):
		var synergy_name: String = _synergy_display_name(src.substr(8))
		return synergy_name if not synergy_name.is_empty() else "羁绊"
	if src.begins_with("art_frame:"):
		var art_title: String = _mounted_artwork_title(src.substr(10))
		return ("名作「%s」" % art_title) if not art_title.is_empty() else "装饰画框"
	if src.begins_with("art_space:"):
		var space_parts: PackedStringArray = src.split(":")
		var rule_id: String = space_parts[2] if space_parts.size() >= 3 else ""
		var cfg: RefCounted = _get_spatial_rules_cfg()
		if cfg != null:
			var rule: Dictionary = cfg.get_environment_rule_by_id(rule_id)
			var rule_name: String = str(rule.get("name", "")).strip_edges()
			if not rule_name.is_empty():
				return rule_name
		return "展厅效果"
	if src.begins_with("art_resonance:"):
		var res_parts: PackedStringArray = src.split(":")
		var deck_text: String = res_parts[1] if res_parts.size() >= 2 else ""
		if deck_text.is_valid_int():
			var deck_idx: int = int(deck_text)
			if deck_idx >= 0:
				var res_name: String = ""
				if _host != null:
					var art_sys: Variant = _host.get("_artworks")
					if art_sys != null and art_sys.has_method("get_deck_resonance_state"):
						var st: Dictionary = art_sys.call("get_deck_resonance_state", deck_idx)
						res_name = str(st.get("name", "")).strip_edges()
				if res_name.is_empty():
					var cfg2: RefCounted = _get_spatial_rules_cfg()
					if cfg2 != null:
						var rules_list: Array = cfg2.get_resonance_rules()
						if not rules_list.is_empty():
							res_name = str((rules_list[rules_list.size() - 1] as Dictionary).get("name", "")).strip_edges()
				if not res_name.is_empty():
					return "%d 层·%s" % [deck_idx + 1, res_name]
		return "展厅效果"
	if src.begins_with("art_"):
		return "展厅效果"
	if src.begins_with("weather:"):
		var parts: PackedStringArray = src.split(":")
		var weather_name: String = _weather_display_name(parts[1] if parts.size() >= 2 else "")
		return weather_name if not weather_name.is_empty() else "天气"
	if src.begins_with("crew_pump_aura:") or src.begins_with("crew_stat_aura:") or src.begins_with("work:"):
		var parts: PackedStringArray = src.split(":")
		var crew_name: String = _crew_display_name(parts[1] if parts.size() >= 2 else "")
		return ("%s特性" % crew_name) if not crew_name.is_empty() else "船员特性"
	if src.begins_with("event:"):
		var parts: PackedStringArray = src.split(":")
		var event_name: String = _event_display_name(parts[1] if parts.size() >= 2 else "")
		return ("事件「%s」" % event_name) if not event_name.is_empty() else "事件效果"
	if src.begins_with("status:"):
		return "临时状态"
	match src:
		"difficulty":
			return "难度"
		"ship.wave":
			return "浪涌吃水"
		"ship.draft":
			return "吃水档"
		"external_pump_bonus":
			return "外部泵效"
		"hull_status:damaged":
			return "船体受损"
		"hull_status:critical":
			return "船体重损"
	return src


func _get_spatial_rules_cfg() -> RefCounted:
	if _spatial_rules_cfg == null:
		var inst: RefCounted = SpatialRulesScript.new()
		inst.load_from_file(SpatialRulesScript.DEFAULT_PATH)
		_spatial_rules_cfg = inst
	return _spatial_rules_cfg


func _block_display_name(block_id: String) -> String:
	if _host == null or block_id.is_empty():
		return ""
	var key := StringName(block_id)
	var grid: Variant = _host.get("_grid")
	if grid is GridModel:
		var card_def: Variant = (grid as GridModel).block_rules.get(key)
		if card_def is BlockDefinition:
			var disp: String = str((card_def as BlockDefinition).display_name).strip_edges()
			if not disp.is_empty():
				return disp
	var controller: Variant = _host.get("_controller")
	if controller != null and controller.has_method("definition_for"):
		var ctl_def: Variant = controller.call("definition_for", key)
		if ctl_def is BlockDefinition:
			var disp2: String = str((ctl_def as BlockDefinition).display_name).strip_edges()
			if not disp2.is_empty():
				return disp2
	var catalog: Variant = _host.get("_catalog")
	if catalog is Dictionary:
		var entry: Variant = (catalog as Dictionary).get(key)
		if entry is BlockDefinition:
			var disp3: String = str((entry as BlockDefinition).display_name).strip_edges()
			if not disp3.is_empty():
				return disp3
		elif entry is Dictionary:
			var disp4: String = str((entry as Dictionary).get("display_name", (entry as Dictionary).get("name", ""))).strip_edges()
			if not disp4.is_empty():
				return disp4
	return ""


func _synergy_display_name(synergy_id: String) -> String:
	if _host == null or synergy_id.is_empty():
		return ""
	var crew: CrewSystem = _host.get("_crew") as CrewSystem
	if crew == null or crew.synergies == null:
		return ""
	for card_var: Variant in crew.synergies.cards:
		if card_var is Dictionary:
			var card: Dictionary = card_var as Dictionary
			if str(card.get("id", "")) == synergy_id:
				return str(card.get("name", "")).strip_edges()
	return ""


func _crew_display_name(crew_id: String) -> String:
	if _host == null or crew_id.is_empty():
		return ""
	var crew: CrewSystem = _host.get("_crew") as CrewSystem
	if crew == null:
		return ""
	var card: Dictionary = crew.get_registry().get_card(StringName(crew_id))
	return str(card.get("name", "")).strip_edges()


func _weather_display_name(weather_id: String) -> String:
	if _host == null or weather_id.is_empty():
		return ""
	var weather: WeatherSystem = _host.get("_weather") as WeatherSystem
	if weather == null:
		return ""
	var registry: WeatherCardRegistry = weather.get_registry()
	if registry == null:
		return ""
	var card: Dictionary = registry.get_card(StringName(weather_id))
	return str(card.get("name", "")).strip_edges()


func _mounted_artwork_title(occupant_text: String) -> String:
	if _host == null or not occupant_text.is_valid_int():
		return ""
	var artworks: ArtworkSystem = _host.get("_artworks") as ArtworkSystem
	if artworks == null:
		return ""
	var artwork_id: StringName = artworks.get_mounted_artwork(int(occupant_text))
	if artwork_id == &"":
		return ""
	var registry: Variant = _host.get("_art_registry")
	if registry is ArtworkCardRegistry:
		var card: Dictionary = (registry as ArtworkCardRegistry).get_card(artwork_id)
		var title: String = str(card.get("title", "")).strip_edges()
		if not title.is_empty():
			return title
	return "名作"


func _event_display_name(event_id: String) -> String:
	if _host == null or event_id.is_empty():
		return ""
	var events: Variant = _host.get("_event_system")
	if events is EventSystem:
		var registry: EventCardRegistry = (events as EventSystem).get_registry()
		if registry != null:
			var card: Dictionary = registry.get_card(StringName(event_id))
			var title: String = str(card.get("title", card.get("name", ""))).strip_edges()
			if not title.is_empty():
				return title
	return ""


func _collect_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if _host == null:
		return rows
	var flood: FloodSystem = _host.get("_flood") as FloodSystem
	var hazards: HazardManager = _host.get("_hazards") as HazardManager
	var economy: ScrapEconomy = _host.get("_economy") as ScrapEconomy
	var crew: CrewSystem = _host.get("_crew") as CrewSystem
	var weather: WeatherSystem = _host.get("_weather") as WeatherSystem
	var ops: M2DeckOps = _host.get("_ops") as M2DeckOps
	var physics: ShipPhysics = ops.physics if ops != null else null
	var voyage: Variant = _host.get("voyage")
	var cycle: GameCycle = _host.get("_cycle") as GameCycle
	var artworks: ArtworkSystem = _host.get("_artworks") as ArtworkSystem
	var shared_stack: ModifierStack = flood.get_stat_modifier_stack() if flood != null else null

	# ── 组 1：船体（4 行）──
	var hull_cur: int = hazards.get_hull() if hazards != null else 0
	var hull_max: int = hazards.get_hull_max() if hazards != null else 0
	rows.append({"group": "船体", "index": 1, "name": "船体 HP / 上限", "value": "%d / %d" % [hull_cur, hull_max],
		"detail": "随甲板总列数增长，最低 4 点、最高 12 点；过夜恢复 1 点"})

	var dmg_taken: float = hazards.shared_eval(1.0, &"hull_damage_taken_mult") if hazards != null else 1.0
	var dmg_clamp: String = " [护栏生效：下限 0]" if dmg_taken < 0.0 else ""
	rows.append({"group": "船体", "index": 2, "name": "受击乘区", "value": "×%.2f" % maxf(dmg_taken, 0.0),
		"detail": _format_modifier_entries(shared_stack, &"hull_damage_taken_mult", 1.0, maxf(dmg_taken, 0.0), dmg_clamp)})

	var raw_evade: float = shared_stack.evaluate(0.0, &"hull_damage_evade_chance") if shared_stack != null else 0.0
	var evade: float = hazards.get_evade_chance() if hazards != null else clampf(raw_evade, 0.0, 0.60)
	var first_dmg: float = hazards.shared_eval(1.0, &"hull_daily_first_damage_mult") if hazards != null else 1.0
	var mit_bank: float = hazards.get_mitigation_bank() if hazards != null else 0.0
	var evade_clamp: String = " [护栏生效：闪避上限 60%]" if raw_evade > 0.60 else ""
	rows.append({"group": "船体", "index": 3, "name": "闪避率 / 首伤 / 小数池", "value": "%.0f%% / ×%.2f / %.2f" % [evade * 100.0, first_dmg, mit_bank],
		"detail": _format_modifier_entries(shared_stack, &"hull_damage_evade_chance", 0.0, evade, evade_clamp)})

	var cap_rem: float = voyage.remaining() if voyage != null else 0.0
	rows.append({"group": "船体", "index": 4, "name": "倾覆倒计时", "value": "%.1f s" % cap_rem,
		"detail": "加权水位 ≥ 75% 持续 10s 倾覆"})

	# ── 组 2：水密（6 行）──
	var w_ratio: float = _host.water_ratio() if _host.has_method("water_ratio") else 0.0
	var comps: Array = flood.get_compartments() if flood != null else []
	var ship_v_cur: float = flood.get_ship_water_volume() if flood != null else 0.0
	var ship_v_max: float = flood.get_ship_water_capacity_vol() if flood != null else 0.0
	rows.append({"group": "水密", "index": 5, "name": "全船水占比 / 储水格", "value": "%.1f%% · 当前 %.1f / 最大 %d 格" % [w_ratio * 100.0, ship_v_cur, int(round(ship_v_max))],
		"detail": "实际全船积水占比（按储水格数加权）· 当前共 %d 舱" % comps.size()})

	var leak_rate: float = flood.get_effective_leak_inflow_rate() if flood != null else 0.0
	var min_leak: float = flood.get_min_effective_leak_inflow_rate() if flood != null else 1.375
	var raw_leak: float = shared_stack.evaluate(2.5, &"leak_inflow_rate") if shared_stack != null else 2.5
	var leak_clamp: String = " [护栏生效：下限标定 %.2f]" % min_leak if raw_leak < min_leak else ""
	var flow_dict: Dictionary = flood.get_ship_water_flows_vol_per_sec() if flood != null else {"in_vol": 0.0, "out_vol": 0.0, "net_vol": 0.0}
	var in_g: float = float(flow_dict.get("in_vol", 0.0))
	var out_g: float = float(flow_dict.get("out_vol", 0.0))
	var net_g: float = float(flow_dict.get("net_vol", 0.0))
	var base_hole_g: float = flood.get_ship_single_hole_base_vol_per_sec() if flood != null else 0.2
	var eff_hole_g: float = flood.get_ship_single_hole_eff_vol_per_sec() if flood != null else 0.2
	if absf(in_g) < 0.0005:
		in_g = 0.0
	if absf(out_g) < 0.0005:
		out_g = 0.0
	if absf(net_g) < 0.0005:
		net_g = 0.0
	var net_str: String = "0.00" if net_g == 0.0 else ("%+.2f" % net_g)
	var rej_g: float = float(flow_dict.get("rejected_vol", 0.0))
	var rej_txt: String = (" · 满舱拒收 %.2f 格/秒" % rej_g) if rej_g > 0.0005 else ""
	rows.append({"group": "水密", "index": 6, "name": "连续进水 / 排水 / 净变化", "value": "进 +%.2f 格/秒 · 排 -%.2f 格/秒 · 净 %s 格/秒%s" % [in_g, out_g, net_str, rej_txt],
		"detail": ("当前进排水已按各舱干湿/满舱边界计有效流量；单洞全船级标定（4 列 8 格标准舱）基础 %.2f 格/秒、当前 %.2f 格/秒；修饰器明细：" % [base_hole_g, eff_hole_g]) + _format_modifier_entries(shared_stack, &"leak_inflow_rate", 2.5, leak_rate, leak_clamp)})

	var eff_pumps: int = 0
	var red_pumps: int = 0
	var fault_pumps: int = 0
	if flood != null:
		for load_cell: Variant in flood.get_load_cells():
			var cell: Vector2i = load_cell as Vector2i
			if flood.is_pump_cell_redundant(cell):
				red_pumps += 1
			elif flood.is_pump_cell_effective(cell):
				eff_pumps += 1
			if flood.power_status(cell) != "":
				fault_pumps += 1
	var rated_pump_g: float = float(flow_dict.get("rated_pump_vol", 0.0))
	var design_load_d: float = flood.get_pump_design_load() if flood != null else 0.0
	rows.append({"group": "水密", "index": 7, "name": "水泵运转", "value": "生效 %d / 待机 %d / 异常 %d · 水泵总功率 %d" % [eff_pumps, red_pumps, fault_pumps, roundi(design_load_d)],
		"detail": "全船水泵总功率只计各舱生效泵（同舱冗余待机泵不计）；额定排水能力 %.2f 格/秒（仅能力参考，干舱泵实际排水为 0）" % rated_pump_g})

	var fac_summary: Dictionary = flood.get_effective_pump_facility_efficiency_summary() if flood != null else {"min_mult": 1.0, "max_mult": 1.0, "effective_pump_count": 0}
	var fac_min: float = float(fac_summary.get("min_mult", 1.0))
	var fac_max: float = float(fac_summary.get("max_mult", fac_min))
	var fac_text: String = ("%s" % _format_pump_eff_pct(fac_min)) if absf(fac_max - fac_min) <= 0.0001 else ("%s–%s" % [_format_pump_eff_pct(fac_min), _format_pump_eff_pct(fac_max)])
	var pump_clamp: String = "（已达设施增益上限 ×1.55）" if fac_max >= 1.55 - 0.0001 else ""
	var div_mult: float = flood.get_pump_group_diversion_multiplier() if flood != null else 1.0
	var final_min_pct := _format_pump_eff_pct(fac_min * div_mult)
	var final_max_pct := _format_pump_eff_pct(fac_max * div_mult)
	var final_text: String = final_min_pct if absf(fac_max - fac_min) <= 0.0001 else ("%s–%s" % [final_min_pct, final_max_pct])
	var div_active: bool = flood.is_pump_group_diversion_active() if flood != null else false
	var div_detail := ""
	var is_night_now: bool = flood != null and flood.get_phase() == GameCycle.Phase.NIGHT
	var diff_now: String = voyage.difficulty_id if voyage != null else "normal"
	var day_now: int = cycle.day_index if cycle != null else 1
	var diff_list_cfg: Array = physics.config.get("pump_group_load", {}).get("difficulty_ids", ["lunatic"]) if physics != null else ["lunatic"]
	var is_calm_normal_night: bool = is_night_now and not diff_list_cfg.has(diff_now) and not (voyage != null and voyage.climax(day_now)) and (voyage == null or str(voyage.voyage_mode) != "endless")
	if not div_active:
		if is_calm_normal_night:
			div_detail = "今夜海况平稳，水泵可全力运转（无高压夜船舷排水分流）"
		elif not is_night_now:
			div_detail = "白昼或非夜间阶段不触发船舷排水分流，水泵全力运转"
		elif div_mult >= 0.9999:
			div_detail = "当前水泵总功率未超过免分流额度，或处于豁免难度，船舷排水分流效率为 100%"
		else:
			div_detail = "当前未触发船舷排水分流，水泵全力运转"
	elif div_mult >= 0.9999:
		div_detail = "高压夜排水分流判定已激活，但水泵总功率未超过免分流线，分流效率仍为 100%"
	else:
		var free_draw_n: int = int(physics.config.get("pump_group_load", {}).get("free_power_draw", 4)) if physics != null else 4
		div_detail = "风浪顶压船舷排水口，全船水泵总功率超过 %d 后会产生排水分流，每台泵效率按比例分摊；增设电源只解决供电不足，减少同时投入的水泵可提高单泵效率" % free_draw_n
	rows.append({"group": "水密", "index": 8, "name": "抽水效率", "value": "设施增益 %s · 船舷排水分流效率 %.2f%% · 最终效率 %s" % [fac_text, div_mult * 100.0, final_text],
		"detail": "%s；设施增益按各舱生效泵全局/楼层/分舱泵效汇总（上限 ×1.55）%s，最终效率为设施增益与船舷排水分流 G 的乘积" % [div_detail, pump_clamp]})

	var dawn_drain: float = flood.dawn_drain_ratio() if flood != null else 0.6
	rows.append({"group": "水密", "index": 9, "name": "黎明排水比 / 泡水伤", "value": "%.0f%% / 1 点" % (dawn_drain * 100.0),
		"detail": "排水比范围 0~100%；任一舱 ≥ 80% 黎明固定 -1 船体"})

	var tier_label: String = str(physics.tier.label) if physics != null else "常态"
	var load_ratio: float = float(physics.load_ratio) if physics != null else 0.0
	var dry_draft_r: float = float(physics.dry_draft_ratio) if physics != null else 0.0
	var stab_lbl: String = physics.get_stability_label() if physics != null else "重心平稳"
	rows.append({"group": "水密", "index": 10, "name": "吃水档与重心", "value": "%s（吃水载荷 %.1f%%）· 干船吃水 %.1f%% · %s" % [tier_label, load_ratio * 100.0, dry_draft_r * 100.0, stab_lbl],
		"detail": "船体干重 %.1f / 底层浮力 %.1f（余量 %.1f）；区别于第 5 行真实积水占比，换档改变底舱漏率 · %s" % [
			physics.get_dry_weight() if physics != null else 0.0, physics.get_reserve_buoyancy() if physics != null else 0.0,
			physics.get_buoyancy_margin() if physics != null else 0.0,
			physics.get_stability_advice() if physics != null else "保持重物靠下放"]})

	# ── 组 3：电力（4 行）──
	var trip_pct: float = flood.get_effective_power_trip_threshold_pct() if flood != null else 65.0
	var trip_cap: float = flood.get_power_trip_threshold_cap_pct() if flood != null else 80.0
	var raw_trip: float = shared_stack.evaluate(65.0, &"power_trip_threshold_pct") if shared_stack != null else 65.0
	var trip_clamp: String = " [护栏生效：20~%.0f%%]" % trip_cap if (raw_trip < 20.0 or raw_trip > trip_cap) else ""
	rows.append({"group": "电力", "index": 11, "name": "跳闸阈值 / 安全裕度", "value": "%.0f%%" % trip_pct,
		"detail": _format_modifier_entries(shared_stack, &"power_trip_threshold_pct", 65.0, trip_pct, trip_clamp)})

	var trip_delay: float = flood.get_stat(&"power_trip_delay_seconds", 0.0) if flood != null else 0.0
	var auto_reset: float = flood.get_stat(&"power_auto_reset_per_day", 0.0) if flood != null else 0.0
	var surge_pct: float = clampf(flood.get_stat(&"power_surge_trip_chance", 1.0) if flood != null else 1.0, 0.0, 1.0)
	rows.append({"group": "电力", "index": 12, "name": "延时 / 自动合闸 / 浪涌率", "value": "%.1fs / %d 次 / %.0f%%" % [maxf(trip_delay, 0.0), roundi(maxf(auto_reset, 0.0)), surge_pct * 100.0],
		"detail": _format_modifier_entries(shared_stack, &"power_trip_delay_seconds", 0.0, maxf(trip_delay, 0.0))})

	var reset_base: float = flood.get_value("breaker_reset_hold_sec") if flood != null else 1.2
	var reset_sec: float = CrewTraits.reset_seconds(null, Vector2i(-1, -1), flood, reset_base)
	var reset_clamp: String = " [护栏生效：下限 0.5s]" if reset_sec <= 0.5 else ""
	rows.append({"group": "电力", "index": 13, "name": "合闸用时", "value": "%.2f s" % reset_sec,
		"detail": _format_modifier_entries(shared_stack, &"crew.reset_seconds", reset_base, reset_sec, reset_clamp)})

	var src_count: int = flood.get_sources().size() if flood != null else 0
	var load_count: int = flood.get_load_cells().size() if flood != null else 0
	var fault_count: int = flood.get_fault_cells().size() if flood != null else 0
	rows.append({"group": "电力", "index": 14, "name": "电源 / 负载 / 故障", "value": "%d 源 / %d 载 / %d 故障" % [src_count, load_count, fault_count],
		"detail": "区分无电与超载"})

	# ── 组 4：危机（4 行）──
	var spawn_iv: float = hazards.get_spawn_interval() if hazards != null else 6.0
	var max_act: int = hazards.get_max_active() if hazards != null else 4
	var h_stack: ModifierStack = hazards.get_stat_modifier_stack() if hazards != null else null
	var spawn_rate_mult: float = h_stack.evaluate(1.0, &"spawn_rate_mult") if h_stack != null else 1.0
	var profile_rate: float = float(hazards.get_current_pressure_profile().get("rate_multiplier", spawn_rate_mult)) if hazards != null else spawn_rate_mult
	var planned_endless := weather != null and hazards != null and weather.endless.rate > 0.0
	if planned_endless:
		profile_rate = weather.endless.effective(hazards)
		spawn_iv = weather.endless.base_interval / profile_rate
	var detail_15: String = ("计划速率 ×%.4f（含补足尝试）" if planned_endless else "速率 ×%.4f") % profile_rate
	if _host != null and _host.has_method("is_solo_opening_ramp_active") and bool(_host.call("is_solo_opening_ramp_active")):
		var raw_diff_rate: float = Difficulty.mult(str((_host.get("voyage") as Object).get("difficulty_id")), "hazard_rate_mult") if _host.get("voyage") != null else 1.0
		detail_15 += " · 单人起坡（难度原值 ×%.2f）" % raw_diff_rate
	var src_detail_15: String = _format_modifier_entries(h_stack, &"spawn_rate_mult", 1.0, spawn_rate_mult)
	if not src_detail_15.contains("无外部修正"):
		detail_15 += " · " + src_detail_15
	rows.append({"group": "危机", "index": 15, "name": "灾害间隔 / 并发上限", "value": "%.2f s / %d" % [spawn_iv, max_act],
		"detail": detail_15})

	var rep_s: float = hazards.get_repair_seconds() if hazards != null else 3.0
	var brk_s: float = hazards.get_breach_seconds() if hazards != null else 25.0
	rows.append({"group": "危机", "index": 16, "name": "单洞修补 / 超时", "value": "%.1f s / %.0f s" % [rep_s, brk_s],
		"detail": "超时固定 -1 船体"})

	var shortfall: Array = physics.support_shortfall_floors if physics != null else []
	var s_rules: Dictionary = physics.get_support_config() if physics != null else {}
	var hw_text: String = "%.1f" % float(s_rules.get("undersupported_hole_weight", 2.0))
	var leak_pct: int = roundi(float(s_rules.get("undersupported_leak_inflow_mult", 0.25)) * 100.0)
	var row17_detail: String = "4 层及以上需龙骨柱承重；补建龙骨柱可保持结构稳固"
	if not shortfall.is_empty():
		var floor_names: PackedStringArray = PackedStringArray()
		for sf: Variant in shortfall:
			floor_names.append("%d 层" % (int(sf) + 1))
		row17_detail = "欠支楼层：%s · 破洞权重 ×%s · 破洞进水 +%d%%（补建龙骨柱可解除）" % ["、".join(floor_names), hw_text, leak_pct]
		if shared_stack != null and physics != null:
			var f0: int = int(shortfall[0])
			var fkey: StringName = FloodSystem.floor_stat_key(FloodSystem.STAT_LEAK_INFLOW_RATE, f0)
			row17_detail += "；" + _format_modifier_entries(shared_stack, fkey, 1.0, shared_stack.evaluate(1.0, fkey))
	rows.append({"group": "危机", "index": 17, "name": "结构欠支", "value": "无欠支" if shortfall.is_empty() else "%d 层欠支" % shortfall.size(),
		"detail": row17_detail})

	var weather_status: String = "晴朗"
	var rain_active_card: bool = false
	if weather != null:
		var use_active_set := weather.is_active()
		var ids: Array[StringName] = weather.get_active_card_ids() if use_active_set else weather.get_forecast_card_ids()
		var cards_eff: Array[Dictionary] = weather.get_active_effective_cards() if use_active_set else weather.get_forecast_effective_cards()
		var names_parts := PackedStringArray()
		for card_eff: Dictionary in cards_eff:
			var nm_eff := str(card_eff.get("name", "")).strip_edges()
			if nm_eff != "":
				names_parts.append(nm_eff)
			for chip_var: Variant in (card_eff.get("chips", []) as Array):
				if chip_var is Dictionary and str((chip_var as Dictionary).get("type", "")) == "exposed_roof_inflow":
					rain_active_card = true
		if not names_parts.is_empty():
			weather_status = "+".join(names_parts)
		elif not ids.is_empty():
			var single_card: Dictionary = weather.get_active_card() if use_active_set else weather.get_forecast_card()
			weather_status = str(single_card.get("name", weather_status))
	var row18_value := weather_status
	var row18_detail := "巨浪第 4 夜准入；雷暴降低跳闸阈值"
	if rain_active_card and flood != null:
		var exposed_total: int = flood.get_total_exposed_roof_columns()
		var rain_g_sec: float = flood.get_exposed_roof_rain_vol_per_sec()
		row18_value = "%s · %d 列露天 · 预计每秒渗入 %.2f 格" % [weather_status, exposed_total, rain_g_sec]
		row18_detail = "按各舱独立露天顶列计雨，同一列贯通多层只按顶层计一次；每露天列约 0.02 格/秒，全遮挡不进雨"
	rows.append({"group": "危机", "index": 18, "name": "天气状态", "value": row18_value,
		"detail": row18_detail})

	# ── 组 5：经济（3 行）──
	var scrap: int = economy.get_scrap() if economy != null else 0
	var jade: int = economy.get_spirit_jade() if economy != null else 0
	var balance_detail := "当前可用资源余额"
	var monsters := _host.get("sea_monster_adapter") as SeaMonsterAdapter
	if monsters != null and not monsters.loot_text().is_empty():
		balance_detail += "\n第 %d 天 · %s" % [monsters.last_loot.day, monsters.loot_text()]
	rows.append({"group": "经济", "index": 19, "name": "废料 / 奉纳玉", "value": "%d / %d" % [scrap, jade],
		"detail": balance_detail})

	var raw_gain: float = economy.shared_eval(1.0, &"scrap_gain_mult") if economy != null else 1.0
	var gain_mult: float = clampf(raw_gain, 0.0, SCRAP_GAIN_MULT_MAX) if is_finite(raw_gain) else 1.0
	var raw_daily: float = economy.shared_eval(0.0, &"scrap_daily_bonus") if economy != null else 0.0
	var daily_bonus: int = roundi(clampf(raw_daily, 0.0, SCRAP_DAILY_BONUS_MAX)) if is_finite(raw_daily) else 0
	var est_repair: int = economy.get_night_repair_cap() if economy != null else 25
	if _night_reward_cache.is_empty():
		_night_reward_cache = ConfigLoader.load_dict("res://data/m2_config.json").get("night_reward", {})
	var survive_base: int = int(_night_reward_cache.get("survive_night", 15))
	# 与 ScrapEconomy 实际入账口径一致：抢修单笔先乘产出取整、逐笔累计至封顶；只要单笔取整后为正即可修满封顶。
	var per_repair_base: int = maxi(0, int(_night_reward_cache.get("per_repair", 5)))
	var per_repair_net: int = maxi(0, roundi(float(per_repair_base) * gain_mult))
	var repair_after: int = est_repair if per_repair_net > 0 else 0
	var survive_after: int = maxi(0, roundi(float(survive_base) * gain_mult))
	var daily_after: int = maxi(0, roundi(float(daily_bonus) * gain_mult)) if daily_bonus > 0 else 0
	var est_total: int = repair_after + survive_after + daily_after
	rows.append({"group": "经济", "index": 20, "name": "今晚收入上限", "value": "收入上限 %d 废料" % est_total,
		"detail": "维修单笔 %d 乘产出倍率 %.2f 取整为 %d，逐笔累计至 %d 封顶（计入 %d）+ 过夜奖励乘产出（%d）+ 日结额外乘产出（%d）；白昼派遣收益不并入夜间上限" % [
			per_repair_base, gain_mult, per_repair_net, est_repair, repair_after, survive_after, daily_after]})

	var raw_cost: float = economy.shared_eval(1.0, &"scrap_cost_mult") if economy != null else 1.0
	var cost_mult: float = maxf(raw_cost, SCRAP_COST_MULT_MIN) if is_finite(raw_cost) else 1.0
	var econ_flags := PackedStringArray()
	if raw_cost < SCRAP_COST_MULT_MIN:
		econ_flags.append("造价护栏≥0.5")
	if raw_gain > SCRAP_GAIN_MULT_MAX:
		econ_flags.append("产出护栏≤2.0")
	if raw_daily > SCRAP_DAILY_BONUS_MAX:
		econ_flags.append("日结护栏≤12")
	var econ_clamp: String = " [护栏生效：%s]" % "、".join(econ_flags) if not econ_flags.is_empty() else ""
	rows.append({"group": "经济", "index": 21, "name": "产出 / 造价 / 日结", "value": "×%.2f / ×%.2f / +%d" % [gain_mult, cost_mult, daily_bonus],
		"detail": _format_modifier_entries(shared_stack, &"scrap_gain_mult", 1.0, gain_mult, econ_clamp)})

	# ── 组 6：船员（4 行）──
	var slots: int = crew.get_unlocked_crew_slots() if crew != null else 0
	var next_col: int = crew.get_next_slot_threshold_columns(slots) if crew != null else -1
	var cur_col: int = ops.get_total_deck_columns() if ops != null and ops.has_method("get_total_deck_columns") else 0
	var cur_cells: int = cur_col * 2
	rows.append({"group": "船员", "index": 22, "name": "槽位进度", "value": "%d 槽 · 甲板 %d 列（%d 格）" % [slots, cur_col, cur_cells],
		"detail": ("下一槽：%d 列（%d 格）" % [next_col, next_col * 2]) if next_col > 0 else "已满槽"})

	var raw_rep_spd: float = flood.get_stat(&"crew.repair_speed", 1.0) if flood != null else 1.0
	var raw_bail_spd: float = flood.get_stat(&"crew.bail_speed", 1.0) if flood != null else 1.0
	var raw_mv_spd: float = flood.get_stat(&"crew.move_speed", 1.0) if flood != null else 1.0
	# 第 24a 棒：账本与运行统一走 CrewTraits [0.25, 1.85] 封顶口径；超限透明标注上限。
	var rep_spd: float = CrewTraits.clamp_work_rate(raw_rep_spd)
	var bail_spd: float = CrewTraits.clamp_work_rate(raw_bail_spd)
	var mv_spd: float = CrewTraits.clamp_move_speed_mult(raw_mv_spd)
	var work_capped: bool = raw_rep_spd > CrewTraits.WORK_RATE_MAX + 0.0001 or raw_bail_spd > CrewTraits.WORK_RATE_MAX + 0.0001 or raw_mv_spd > CrewTraits.MOVE_SPEED_MAX + 0.0001
	var row23_detail: String = _format_modifier_entries(shared_stack, &"crew.repair_speed", 1.0, rep_spd)
	if work_capped:
		row23_detail += " | 上限 ×1.85（已封顶）"
	rows.append({"group": "船员", "index": 23, "name": "工作乘区（修/舀/移）", "value": "×%.2f / ×%.2f / ×%.2f" % [rep_spd, bail_spd, mv_spd],
		"detail": row23_detail})

	var syn_badges: Array = crew.synergies.badges if crew != null and crew.synergies != null else []
	var syn_active: int = 0
	for b: Dictionary in syn_badges:
		if bool(b.get("active", false)):
			syn_active += 1
	var syn_detail: String = "同卡仅取最高已达成档位"
	if crew != null and crew.synergies != null and crew.synergies.has_method("get_capped_stats"):
		var capped_map: Dictionary = crew.synergies.get_capped_stats()
		if not capped_map.is_empty():
			var cap_parts := PackedStringArray()
			for c_var: Variant in capped_map.values():
				if c_var is Dictionary:
					var cd: Dictionary = c_var as Dictionary
					cap_parts.append(CrewInfoText.format_modifier({
						"stat_key": str(cd.get("stat_key", "")),
						"op": str(cd.get("op", "ADD")),
						"value": float(cd.get("cap", 0.0)),
					}))
			if not cap_parts.is_empty():
				syn_detail += " · " + " / ".join(cap_parts) + "（羁绊加成已达上限）"
	rows.append({"group": "船员", "index": 24, "name": "羁绊账目", "value": "激活 %d / 显示 %d" % [syn_active, syn_badges.size()],
		"detail": syn_detail})

	var mounted_count: int = 0
	if artworks != null:
		if artworks.has_method("get_mounted_count"):
			mounted_count = int(artworks.call("get_mounted_count"))
		elif artworks.has_method("get_active_mounts"):
			var active_mounts: Variant = artworks.call("get_active_mounts")
			if active_mounts is Dictionary:
				mounted_count = (active_mounts as Dictionary).size()
	var wet_count: int = 0
	if artworks != null and artworks.has_method("get_wet_count"):
		wet_count = int(artworks.call("get_wet_count"))
	var eff_count: int = maxi(0, mounted_count - wet_count)
	var row25_detail: String = "专武每船限 1；画框上限 3；生效 %d 幅 / 进水暂停 %d 幅" % [eff_count, wet_count]
	var active_res_names: PackedStringArray = PackedStringArray()
	if artworks != null and artworks.has_method("get_active_deck_resonances"):
		for r_info: Dictionary in artworks.call("get_active_deck_resonances") as Array:
			var rname: String = str(r_info.get("name", "")).strip_edges()
			if not rname.is_empty() and not active_res_names.has(rname):
				active_res_names.append(rname)
	if not active_res_names.is_empty():
		row25_detail += " · 同层联展：" + "、".join(active_res_names)
	if artworks != null and artworks.has_method("get_curation_snapshot"):
		var csnap: Dictionary = artworks.call("get_curation_snapshot") as Dictionary
		var theme_names: PackedStringArray = PackedStringArray()
		for t_var: Variant in (csnap.get("themes", []) as Array):
			if t_var is Dictionary:
				var td: Dictionary = t_var as Dictionary
				if int(td.get("count", 0)) >= int(csnap.get("exhibition_threshold", 2)):
					theme_names.append("%s %s" % [str(td.get("name", "")), str(td.get("compact_progress", td.get("progress", "")))])
		if not theme_names.is_empty():
			row25_detail += " · 主题展 " + " · ".join(theme_names)
	if _host != null and _host.has_method("get_gallery_visit_status"):
		var gv_st: Dictionary = _host.call("get_gallery_visit_status") as Dictionary
		if not gv_st.is_empty():
			row25_detail += " · 本局访客 %d/%d" % [int(gv_st.get("completed", 0)), int(gv_st.get("limit", 2))]
			if bool(gv_st.get("can_receive", false)):
				row25_detail += " · 有客来访"
	rows.append({"group": "船员", "index": 25, "name": "专武 / 觉醒 / 名作", "value": "挂画 %d / 3 幅" % mounted_count,
		"detail": row25_detail})

	# ── 组 7：航程（3 行）──
	var day_num: int = cycle.day_index if cycle != null else 1
	var pressure: float = voyage.pressure(day_num) if voyage != null else 1.0
	if weather != null and weather.endless.rate > 0.0:
		pressure = profile_rate
	var climax_txt: String = "（高潮夜）" if (voyage != null and voyage.climax(day_num)) else ""
	rows.append({"group": "航程", "index": 26, "name": "天数 / 压力倍率", "value": "第 %d 天%s · ×%.2f" % [day_num, climax_txt, pressure],
		"detail": "终局夜与无尽模式压力递增"})

	var diff_id: String = voyage.difficulty_id if voyage != null else "normal"
	rows.append({"group": "航程", "index": 27, "name": "难度系数", "value": Difficulty.display_name(diff_id),
		"detail": Difficulty.summary(diff_id)})

	var ap_rem: int = _host.get_day_ap_remaining() if _host.has_method("get_day_ap_remaining") else 0
	var ap_max: int = _host.get_day_ap_max() if _host.has_method("get_day_ap_max") else 0
	var night_dur: float = cycle._get_duration(GameCycle.Phase.NIGHT) if cycle != null else 60.0
	rows.append({"group": "航程", "index": 28, "name": "白昼 AP / 今夜夜长", "value": "%d / %d AP · %.0f s" % [ap_rem, ap_max, night_dur],
		"detail": "夜间时长随难度系数缩放"})

	return rows


func _format_pump_eff_pct(mult: float) -> String:
	var pct := mult * 100.0
	if absf(pct - roundf(pct)) <= 0.05:
		return "%d%%" % roundi(pct)
	return "%.1f%%" % pct


func _make_group_header_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.17, 0.12, 0.90)
	sb.border_color = Color(0.725, 0.569, 0.290, 0.58)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _make_row_stripe_style(is_even: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.055, 0.04, 0.44) if is_even else Color(0.145, 0.105, 0.075, 0.34)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func refresh_now() -> void:
	_dirty = false
	sync_hull_tier_button()
	_cached_rows = _collect_rows()
	for child: Node in _content_box.get_children():
		_content_box.remove_child(child)
		child.queue_free()

	var grp_sb: StyleBoxFlat = _make_group_header_style()
	var even_sb: StyleBoxFlat = _make_row_stripe_style(true)
	var odd_sb: StyleBoxFlat = _make_row_stripe_style(false)

	var current_group: String = ""
	var row_seq: int = 0
	for row: Dictionary in _cached_rows:
		var grp: String = str(row["group"])
		if grp != current_group:
			current_group = grp
			var hdr := Label.new()
			hdr.text = "· %s ·" % grp
			hdr.theme_type_variation = &"SubheadingLabel"
			hdr.add_theme_font_size_override("font_size", 14)
			hdr.add_theme_stylebox_override("normal", grp_sb)
			UkiyoThemePack.apply_dark_label(hdr, UkiyoThemePack.GOLD_TEXT, true)
			_content_box.add_child(hdr)

		var line := UkiyoRichLabel.new()
		line.set_text_variation(&"CaptionLabel")
		line.add_theme_font_size_override("normal_font_size", 13)
		line.add_theme_font_size_override("bold_font_size", 13)
		line.add_theme_color_override("default_color", UkiyoThemePack.MUTED_SAND)
		line.add_theme_stylebox_override("normal", even_sb if (row_seq % 2 == 0) else odd_sb)
		var idx_prefix: String = "%02d." % int(row["index"])
		var body_raw: String = " %s：%s  |  %s" % [str(row["name"]), str(row["value"]), str(row["detail"])]
		line.text = "[b][color=#d8b46c]%s[/color][/b]%s" % [idx_prefix, UkiyoRichLabel.format_semantic_bbcode(body_raw, &"dark")]
		_content_box.add_child(line)
		row_seq += 1
