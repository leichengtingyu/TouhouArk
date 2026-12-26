class_name SandboxHud
extends CanvasLayer

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## 顶部 HUD：天数 / 阶段 / 倒计时 / 当前选中方块 / 船体 / 状态栏 / 废料 / M2 建造工具栏。
##
## 只读展示 + 工具栏按钮，不直接改网格数据；阶段切换走 GameCycle.force_next_phase()。
## 状态栏优先级：结算阶段的夜间战报 > 建造提示。
## 战报一旦送达就锁存到当天结束（进入 DAY 才清除），
## 因此阶段切换、其它提示都不会把它清空或遮挡。
##
## 顶部 56px 包含状态行与船体读数，建造条独立贴底。
const HUD_HEIGHT: float = 34.0
const TOOLBAR_HEIGHT: float = 40.0
const STATUS_FONT_SIZE: int = 14
const TOOLBAR_FONT_SIZE: int = 14
const ROW_SEPARATION: int = 10
const TOOLBAR_SEPARATION: int = 5
const ROW_SIDE_MARGIN: float = 4.0
## 按钮样式盒的内容内边距：默认主题的左右边距太宽，会把最右侧按钮挤出视口。
const BUTTON_MARGIN_X: float = 8.0
const BUTTON_MARGIN_Y: float = 2.0
const HUD_PAPER_KEY: String = "hud_panel_paper"
const HUD_PAPER_MARGIN_PX: float = 22.0
const HUD_ICON_SIZE: int = 18
const HUD_TOOLBAR_ICON_SIZE: int = 16
## 独立 UI 图例（不影响 CrewArtLibrary 域级扫描与局内贴图）：吸水垫 mat_2x1 抽屉卡片改用新编织草垫图标，
## 船舱甲板运行时贴图仍取 art_manifest 的旧防水垫（res://assets/sprites/batch1/anti_slip_mat.png）。
const MAT_2X1_ICON_PATH: String = "res://assets/sprites/ui/mat_2x1_icon.png"
const COLOR_NORMAL: Color = Color(0.92, 0.94, 0.98)
const COLOR_ALIVE: Color = Color(0.45, 0.95, 0.55)
const COLOR_SUNK: Color = Color(0.98, 0.45, 0.45)
## 顶部右侧状态主按钮的最小宽度：保证结算阶段“下一天”不会被裁成“跳过”。
const MAIN_BUTTON_MIN_WIDTH: float = 74.0
## 主推进按钮（进入黑夜 / 下一天）高对比度浮世绘朱红底 + 亮金描边 + 白色粗体字规格。
const MAIN_CTA_BG: Color = Color("c83220")
const MAIN_CTA_BG_HOVER: Color = Color("dc4630")
const MAIN_CTA_BG_PRESSED: Color = Color("a02417")
const MAIN_CTA_BG_DISABLED: Color = Color("6e3029")
const MAIN_CTA_BORDER: Color = Color("f5b82a")
const MAIN_CTA_BORDER_PEAK: Color = Color("ffd75e")
const MAIN_CTA_TEXT: Color = Color("ffffff")
const MAIN_CTA_FONT_PATH: String = "res://assets/fonts/touhouark_serif_bold.otf"
## 底栏右侧操作分区：船体结构工具与【拆除】【修补船体】之间的明显间距。
const TOOLBAR_SECTION_SPACER: float = 22.0
const REMOVE_BG: Color = Color("3b2422")
const REMOVE_BG_HOVER: Color = Color("57302a")
const REMOVE_BG_PRESSED: Color = Color("52231c")
const REMOVE_BG_ACTIVE: Color = Color("8c2f20")
const REMOVE_BORDER: Color = Color("8f4534")
const REMOVE_BORDER_ACTIVE: Color = Color("f08a5c")
const REMOVE_TEXT: Color = Color("f4cdbc")
## 修补船体：受损且废料足够时暖金/工具橙高亮呼吸，满血或不可修时低调常态。
const REPAIR_READY_BG: Color = Color("d9821e")
const REPAIR_READY_BG_HOVER: Color = Color("ee9830")
const REPAIR_READY_BG_PRESSED: Color = Color("b56912")
const REPAIR_READY_BORDER: Color = Color("ffcf6a")
const REPAIR_READY_BORDER_PEAK: Color = Color("fff0b8")
const REPAIR_READY_TEXT: Color = Color("fffbe8")
const REPAIR_IDLE_BG: Color = Color("3a2f24")
const REPAIR_IDLE_BG_HOVER: Color = Color("4a3b2b")
const REPAIR_IDLE_BG_PRESSED: Color = Color("2c241c")
const REPAIR_IDLE_BG_DISABLED: Color = Color("2a2622")
const REPAIR_IDLE_BORDER: Color = Color("7a6040")
const REPAIR_IDLE_TEXT: Color = Color("d9c7a3")
## 第 19 棒：[M] 搬移按钮 — 常态青瓷深绿/青蓝底 + 青蓝描边；选中态提亮为明亮青瓷/湖蓝 + 亮青描边。
## 与右上角朱红【进入黑夜】、锈红【拆除】、暖金【修补船体】保持明显色系区分（红通道始终显著低于青/绿通道）。
const MOVE_BG: Color = Color("1e4d4f")
const MOVE_BG_HOVER: Color = Color("28666a")
const MOVE_BG_PRESSED: Color = Color("183e40")
const MOVE_BORDER: Color = Color("4aa3a8")
const MOVE_TEXT: Color = Color("ffffff")
const MOVE_ACTIVE_BG: Color = Color("2b7a78")
const MOVE_ACTIVE_BG_HOVER: Color = Color("349490")
const MOVE_ACTIVE_BG_PRESSED: Color = Color("22625f")
const MOVE_ACTIVE_BORDER: Color = Color("7fe3e0")
## 第 19 棒：逻辑窄宽紧凑策略 — 逐级压间距/内边距/图标，仍不足再压缩结构工具文案（短名 + 快捷键）。
const TOOLBAR_COMPACT_SEP: int = 3
const TOOLBAR_COMPACT_MARGIN_X: float = 5.0
const TOOLBAR_TIGHT_SEP: int = 2
const TOOLBAR_TIGHT_MARGIN_X: float = 4.0
## M2 Step 2 水电警示横幅（跳闸 / 过载保护缓冲）。
const ALERT_HEIGHT: float = 20.0
const ALERT_FONT_SIZE: int = 12
const COLOR_ALERT_BG: Color = Color(0.62, 0.12, 0.10, 0.94)
const COLOR_ALERT_BUFFER_BG: Color = Color(0.10, 0.32, 0.52, 0.94)
const COLOR_ALERT_BUFFER_URGENT_BG: Color = Color(0.56, 0.28, 0.06, 0.94)
const COLOR_ALERT_DAWN_SAFE_BG: Color = Color("48332cee")
const COLOR_ALERT_DAWN_DAMAGE_BG: Color = Color(0.58, 0.16, 0.10, 0.94)
const ALERT_TRIPPED_TEXT: String = "电源跳闸或水泵短路！在故障设备旁按住 E 复位"
const ALERT_BUFFER_TEXT: String = "过载保护缓冲最长 %.1fs，请降低故障舱水位"

## HUD 请求修船（由场景接到 HazardManager.repair_hull）。
signal repair_requested
## HUD 请求撤销白昼建造/拆除（由场景接到 BuildController.request_undo）。
signal undo_requested
## HUD 顶栏「名作图鉴」按钮被点击（由场景决定打开条件，仅运行中且未被阻塞时打开）。
signal artwork_gallery_requested
signal visitor_reception_requested
## 第 27 棒：白昼「舷边候船」3 选 1 招募入口按钮。
signal dockside_recruit_requested
## 顶部「? 图解」玩法图解弹窗开合状态（场景据此暂停模拟/拦截底层点击）。
signal gameplay_guide_toggled(open: bool)
## 第 20 棒：白昼船员派遣条开合 / 派遣请求（HUD 只转发，由沙盒校验并结算）。
signal crew_dispatch_toggled(open: bool)
signal crew_dispatch_requested(crew_id: StringName, station_id: StringName)

var _catalog: Dictionary = {}
var _cycle: GameCycle = null

var _day_label: Label = null
var _phase_label: Label = null
var _timer_label: Label = null
var _selection_label: Label = null
var _hull_label: Label = null
var _status_label: Label = null
var _scrap_label: Label = null
var _spirit_jade_label: Label = null

var _panel: Panel = null
var _row: HBoxContainer = null
var _toolbar_row: HBoxContainer = null
var _main_button: Button = null
var _main_button_styles: Array[StyleBoxFlat] = []
var _main_button_pulse_time: float = 0.0
var _summary_bar: PanelContainer = null
var _summary_bar_label: Label = null
var _summary_bar_progress: ProgressBar = null
var _summary_now_button: Button = null
var _summary_advancing: bool = false
var _summary_voyage_running: bool = true
var _pause_stamp: PanelContainer = null
var _pause_stamp_label: Label = null
var _night_pause_stamp_on: bool = false
var _main_cta_font: Font = null
var _repair_button_styles: Array[StyleBoxFlat] = []
var _repair_button_pulse_time: float = 0.0
var _timer_toggle_button: Button = null
var _repair_button: Button = null
var _undo_button: Button = null
var _artwork_gallery_button: Button = null
const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const UkiyoTooltipButton = preload("res://scenes/ukiyo_tooltip_button.gd")
const GameplayGuideOverlay = preload("res://scenes/gameplay_guide_overlay.gd")

var _artwork_toast_panel: PanelContainer = null
var _artwork_toast_label: RichTextLabel = null
var _artwork_toast_timer: float = 0.0
var _artwork_toast_message: String = ""
var _last_gallery_alert: Dictionary = {}
## 只读积水/电力系统引用：用于超载直白指引与新手提示。
var _flood: FloodSystem = null
## 破窗/破洞超时爆发醒目红字通知（不拦截鼠标，仅提示）。
var _breach_notice_panel: PanelContainer = null
var _breach_notice_label: Label = null
var _breach_notice_timer: float = 0.0
var _breach_notice_message: String = ""

## HUD 自己缓存一份状态，用于修船按钮的可用性判定与首帧主动刷新。
var _hull: int = 0
var _hull_max: int = 0
var _scrap: int = 0
var _spirit_jade: int = 0
var _phase: int = GameCycle.Phase.DAY
var _repair_cost: int = 0

## 锁存的夜间战报文本与是否有效。
var _report_text: String = ""
var _report_active: bool = false
## 水电警示横幅：跳闸文案优先于过载缓冲倒计时。
var _alert_label: Label = null
var _alert_tripped: bool = false
var _alert_buffer_seconds: float = 0.0
var _dawn_summary_active: bool = false
var _dawn_summary_text: String = ""
var _dawn_crew_summary_text: String = ""
var _dawn_flood_damaged: bool = false
## 第 6B 棒：HUD 标价/悬停报价统一走 ScrapEconomy.quote_build_cost。
var _economy: ScrapEconomy = null
var _tool_quote_specs: Dictionary = {}
## 第 19 棒：结构工具全量文案 / 窄屏短文案（mode → String），与图标备份（Button → Texture2D）。
var _tool_full_texts: Dictionary = {}
var _tool_compact_texts: Dictionary = {}
var _toolbar_icon_backup: Dictionary = {}
var _toolbar_margin_x: float = BUTTON_MARGIN_X
var _toolbar_compact_level: int = -1
var _toolbar_layout_width: float = -1.0
var _toolbar_layout_dirty: bool = true
## 第 19 棒：搬移工具提示文本与最近一次预览状态（用于区分「无法搬移：…」与搬移操作提示）。
var _move_hint_text: String = ""
var _move_preview_state: int = BuildController.PreviewState.OK
var _furniture_quote_specs: Dictionary = {}
var _raw_furniture_entries: Dictionary = {}
var _procedural_icons: Dictionary = {}
var _ukiyoe_resource_icons: Dictionary = {}
## 独立 UI 图例贴图缓存（按路径缓存；不写入 _hud_icons，不参与 10 枚 HUD 图标计数）。
var _ui_icon_overrides: Dictionary = {}
var _last_quote_signature: String = ""
## 建造提示文本（只在白昼有意义）。
var _hint_text: String = ""
## 建造预览可达性预警文本（由 BuildController 广播，空串表示无预警）。
var _access_warning_text: String = ""
## 视角模式胶囊（M2 Step 3a）：放在右下角安全区外侧，不挤占顶栏与水电告警横幅。
var _camera_capsule_button: Button = null
var _camera_mode_name: StringName = CameraRig.MODE_OVERVIEW
var _camera_zoom: float = 1.0
## 3a-fix 工具栏双向同步高亮状态。
var _tool_buttons: Dictionary = {}
var _furniture_buttons: Dictionary = {}
var _current_build_mode: int = BuildController.BuildMode.FURNITURE
var _current_selected_block: StringName = &""
## 3a-undo 可视化撤销按钮状态。
var _undo_stack: BuildUndoStack = null
var _undo_count: int = 0
var _undo_latest_label: String = ""
## 3b 多角色协同：指令胶囊与新同伴入队提示。
var _crew_system: CrewSystem = null
var _crew_stance_button: Button = null
var _crew_stance_name: StringName = CrewSystem.STANCE_AUTO
var _recruit_notice_text: String = ""
## 2a-hotfix：结算阶段的同伴登船提示改为黎明横幅独立一行，不再追加进顶栏战报（防与指令胶囊重叠）。
var _dawn_recruit_notice_text: String = ""
## 4a 夜间危机概览（只读查询）。
var _hazard_manager: HazardManager = null
## 4b 独立外挂同伴头像条（左下角安全区）。
var _crew_strip: HudCrewStrip = null
## M3 Batch 3 美术资源库与 HUD 图标映射缓存（缺图自动回退原样式）。
var _art_lib: CrewArtLibrary = null
var _hud_icons: Dictionary = {}
var _alert_icon: TextureRect = null
## M3 Step 1 天气预告标签与预警横幅。
var _weather_label: Label = null
var _weather_lookout_hint_active: bool = false
var _difficulty_label: Label = null
var _difficulty_id: String = "normal"
var voyage_frozen := false
var voyage_title := ""
var peak_night: bool = false
var _forecast_card_data: Dictionary = {}
var _active_weather_data: Dictionary = {}
var _weather_active: bool = false
var _weather_warning_label: Label = null
var _weather_warning_timer: float = 0.0
var _weather_system: WeatherSystem = null
var _space_warning_panel: PanelContainer = null
## 真实账本节点与入口按钮引用（按钮是 HudLedger 子节点，禁止写死为 HUD 直接子节点）。
var _ledger: Control = null
var _ledger_toggle_button: Control = null
var _space_warning_lines: Array[Label] = []
var _space_warning_items: Array[Dictionary] = []
var _space_local_remaining: Dictionary = {}
var _command_bar: HBoxContainer = null
var _command_focus_btn: Button = null
var _command_power_btn: Button = null
var _command_uses_label: Label = null
var _command_feedback_label: Label = null
var _command_feedback_timer: float = 0.0
var _command_host: Node = null
## M3 Step 2a 独立 P 社事件弹窗子节点。
var _event_modal: EventModal = null
var _event_system: EventSystem = null
## M3 Step 2b 外挂白昼行动点面板与限定家具副栏、黎明保底奉纳玉提示。
var _day_actions: HudDayActions = null
## 第 20 棒：白昼船员派遣系统引用与底部派遣条、首次招募引导状态。
var _dispatch: CrewDispatchSystem = null
var _crew_dispatch: HudCrewDispatch = null
var _dispatch_restore_visibility: Dictionary = {}
var _dispatch_first_recruit_hint_pending: bool = false
var _dispatch_first_recruit_hint_done: bool = false
var drawer: SpecialBuildDrawer
var _special_furniture_meta: Dictionary = {}
var _dawn_jade_reward_text: String = ""
var _dawn_salvage_text: String = ""
var _dawn_details := ""
## 旧页签查询接口映射到左侧抽屉开合。
var _grid: GridModel = null
var _active_build_tab: String = "normal"
var _last_opened_build_tab: String = "energy"
var _build_menu_toggle_btn: Button = null
var _build_menu_dot: ColorRect = null
var _build_tab_fortress_btn: Button
var _build_tab_energy_btn: Button = null
var _build_tab_normal_btn: Button = null
var _build_tab_special_btn: Button = null
var _special_tab_dot: ColorRect = null
var _special_tab_has_new_unlock: bool = false
var _energy_tab_dot: ColorRect = null
var _energy_tab_has_new_unlock: bool = false
var _known_blueprints: Dictionary = {}
## 左侧双面板分类与排序真源：block_id -> "energy" / "crew"，以及面板内分组标题。
var _panel_category: Dictionary = {}
var _panel_group: Dictionary = {}
var _panel_order_fortress: Array[StringName] = []
var _panel_order_energy: Array[StringName] = []
var _panel_order_crew: Array[StringName] = []
var _energy_hint_enabled: bool = false
var _crew_panel_header: Label = null
## 顶部「? 玩法图解」常驻按钮与一页式速查弹窗。
var _gameplay_guide_button: Button = null
var _guide_overlay = null

const ENERGY_GROUP_POWER: String = "能源供电"
const ENERGY_GROUP_DRAIN: String = "排水与防滑"
const ENERGY_GROUP_FORTRESS: String = "海上堡垒"
const ENERGY_GROUP_MISC: String = "机关与装饰"


## 顶部状态与读数安全区。
static func get_total_height() -> float:
	return 56.0


func setup(catalog: Dictionary, cycle: GameCycle) -> void:
	_catalog = catalog
	_cycle = cycle
	_load_hud_art()

	_panel = Panel.new()
	_panel.name = "HudPanel"
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_panel.offset_bottom = HUD_HEIGHT
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_main_panel_style()
	add_child(_panel)

	_row = HBoxContainer.new()
	_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_row.offset_bottom = HUD_HEIGHT
	_row.offset_left = 12.0
	_row.offset_right = -12.0
	_row.offset_top = 4.0
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", ROW_SEPARATION)
	_panel.add_child(_row)

	_day_label = _make_label("第 1 天", true, UkiyoThemePack.PAPER_TEXT)
	_phase_label = _make_label("白昼", true, UkiyoThemePack.GOLD_TEXT)
	_timer_label = _make_label("倒计时 -- s", false, UkiyoThemePack.MUTED_SAND)
	_selection_label = _make_label("选中：无", false, UkiyoThemePack.MUTED_SAND)
	_hull_label = _make_label("船体 --", true, UkiyoThemePack.PAPER_TEXT)
	_scrap_label = _make_label("废料 --", true, UkiyoThemePack.GOLD_TEXT)
	_spirit_jade_label = _make_label("奉纳玉 0", true, UkiyoThemePack.GOLD_TEXT)
	_spirit_jade_label.name = "SpiritJadeLabel"
	_row.add_child(_day_label)
	_row.add_child(_phase_label)
	_row.add_child(_timer_label)
	_panel.add_child(_selection_label)
	_selection_label.position = Vector2(14.0, HUD_HEIGHT - 1.0)
	_selection_label.size = Vector2(360.0, 21.0)
	_selection_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_row.add_child(_wrap_label_with_ukiyoe_icon(_hull_label, "hull_ap", "hud_icon_hull"))

	# 状态栏吃掉剩余宽度并开启裁剪：再长的提示也不会把右侧按钮挤出屏幕。
	# 2a-hotfix：最小宽度归零 + 省略号截断，文本严格收束在「指令」胶囊左边界之前。
	_status_label = _make_label("", false, UkiyoThemePack.PAPER_TEXT)
	_status_label.name = "StatusLabel"
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.custom_minimum_size = Vector2.ZERO
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_status_label)

	_crew_stance_button = _make_button("指令: 自主协防", "hud_icon_crew_stance", HUD_ICON_SIZE)
	_crew_stance_button.name = "CrewStanceCapsule"
	_crew_stance_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_crew_stance_button.tooltip_text = "点击或按 %s 键循环切换船员协同指令（自主协防 / 全力抢修 / 专职排水）" % CrewSystem.STANCE_CYCLE_KEY_LABEL
	_crew_stance_button.pressed.connect(func() -> void: EventBus.crew_stance_cycle_requested.emit())
	UkiyoThemePack.attach_keycap(_crew_stance_button, CrewSystem.STANCE_CYCLE_KEY_LABEL, "right", 6.0)
	_row.add_child(_crew_stance_button)
	_refresh_crew_stance_capsule()

	_row.add_child(_wrap_label_with_ukiyoe_icon(_scrap_label, "scrap", "hud_icon_scrap"))
	_row.add_child(_wrap_label_with_ukiyoe_icon(_spirit_jade_label, "spirit_jade"))

	_gameplay_guide_button = _make_button("? 图解")
	_gameplay_guide_button.name = "GameplayGuideButton"
	_gameplay_guide_button.tooltip_text = "玩法图解：一页速查昼夜与胜负、船体结构、供电排水与常用按键（Esc 关闭）"
	UkiyoThemePack.apply_wood_button(_gameplay_guide_button, 18.0, 2.0)
	_gameplay_guide_button.pressed.connect(toggle_gameplay_guide)
	_row.add_child(_gameplay_guide_button)

	_timer_toggle_button = _make_button(_day_timer_text())
	UkiyoThemePack.apply_wood_button(_timer_toggle_button, 12.0, 2.0)
	_timer_toggle_button.pressed.connect(_on_toggle_day_timer)
	_row.add_child(_timer_toggle_button)

	_artwork_gallery_button = _make_button("名作图鉴")
	_artwork_gallery_button.name = "ArtworkGalleryButton"
	_artwork_gallery_button.tooltip_text = "查看已发现与未发现的名作收藏"
	UkiyoThemePack.apply_wood_button(_artwork_gallery_button, 18.0, 2.0)
	_artwork_gallery_button.pressed.connect(func() -> void: artwork_gallery_requested.emit())
	_row.add_child(_artwork_gallery_button)

	_main_button = _make_button("跳过阶段")
	_main_button.name = "MainPhaseButton"
	_main_button.custom_minimum_size = Vector2(MAIN_BUTTON_MIN_WIDTH, 0.0)
	_main_button.pressed.connect(_on_force_phase)
	_row.add_child(_main_button)
	_apply_main_cta_style()

	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.day_started.connect(_on_day_started)
	EventBus.night_started.connect(_on_day_started)
	EventBus.summary_started.connect(_on_day_started)
	EventBus.block_selection_changed.connect(_on_selection_changed)
	EventBus.placement_rejected.connect(_on_placement_rejected)
	EventBus.hull_changed.connect(_on_hull_changed)
	EventBus.night_report.connect(_on_night_report)
	EventBus.scrap_changed.connect(_on_scrap_changed)
	EventBus.spirit_jade_changed.connect(_on_spirit_jade_changed)
	EventBus.event_toast.connect(_on_event_toast)
	EventBus.flood_updated.connect(_sync_power_alert)
	EventBus.build_preview_changed.connect(_on_build_preview_changed)
	EventBus.build_preview_warning_changed.connect(_on_build_preview_warning_changed)
	EventBus.placement_rejected_detail.connect(_on_placement_rejected_detail)
	EventBus.breaker_tripped.connect(_on_breaker_tripped)
	EventBus.breaker_reset.connect(_on_breaker_reset)
	EventBus.overload_buffer_updated.connect(_on_overload_buffer_updated)
	EventBus.build_mode_changed.connect(_on_build_mode_changed)
	EventBus.move_hint_changed.connect(_on_move_hint_changed)
	EventBus.camera_mode_changed.connect(_on_camera_mode_changed)
	EventBus.camera_zoom_changed.connect(_on_camera_zoom_changed)
	EventBus.crew_stance_changed.connect(_on_crew_stance_changed)
	EventBus.companion_recruited.connect(_on_companion_recruited)
	EventBus.hazard_spawned.connect(_on_hazard_count_changed)
	EventBus.hazard_resolved.connect(_on_hazard_count_changed)
	EventBus.weather_forecast_changed.connect(_on_weather_forecast_changed)
	EventBus.weather_state_changed.connect(_on_weather_state_changed)
	EventBus.weather_warning.connect(_on_weather_warning)
	EventBus.event_option_resolved.connect(_on_event_state_updated)
	EventBus.event_modal_closed.connect(_on_event_state_updated_closed)

	_build_alert_banner()
	_build_weather_badge()
	_build_difficulty_badge()
	_build_camera_capsule()
	_build_crew_strip()
	_build_day_actions()
	_build_crew_dispatch()
	_build_event_modal()
	_build_summary_and_pause_overlays()
	_build_artwork_toast()
	_build_breach_notice()

	if _cycle != null:
		_phase = _cycle.phase
		_day_label.text = "第 %d 天" % _cycle.day_index
		_phase_label.text = _phase_text(_cycle.phase)
		_update_main_button_text()


## 启动完成后主动刷新一次 HUD：开局首帧就显示真实的船体与废料，
## 不再停在 “船体 -- / 废料 --” 的空值占位上。
func refresh_now(hull: int, hull_max: int, scrap: int, spirit_jade: int = -1) -> void:
	_hull = hull
	_hull_max = hull_max
	_scrap = scrap
	if spirit_jade >= 0:
		_spirit_jade = spirit_jade
	if _hull_label != null:
		_hull_label.text = "船体 %d/%d" % [hull, hull_max]
	if _scrap_label != null:
		_scrap_label.text = "废料 %d" % scrap
	if _spirit_jade_label != null:
		_spirit_jade_label.text = "奉纳玉 %d" % _spirit_jade
	if _cycle != null:
		_phase = _cycle.phase
		_day_label.text = "第 %d 天" % _cycle.day_index
		_phase_label.text = _phase_text(_cycle.phase)
		_update_main_button_text()
	_refresh_status()
	_refresh_repair_button()
	refresh_build_quotes()


## 绑定废料经济（HUD 标价与建造报价统一读取 quote_build_cost）。
func bind_economy(economy: ScrapEconomy) -> void:
	_economy = economy
	refresh_build_quotes()


## HUD 报价：委托 ScrapEconomy.quote_build_cost（未绑定时回退原价）。
func _quote_cost(base_cost: int) -> int:
	if _economy != null:
		return _economy.quote_build_cost(base_cost)
	return 0 if base_cost <= 0 else base_cost


func _special_base_label(meta: Dictionary, scrap_cost: int) -> String:
	var jade_cost: int = int(meta.get("jade_cost", 0))
	if str(meta.get("label_style", "default")) == "general":
		var label: String = "进阶  %s  %s  ·  %d 废料" % [str(meta.get("short_name", "")), str(meta.get("size_text", "")), scrap_cost]
		if jade_cost > 0:
			label += " + %d 玉" % jade_cost
		return label
	return "%s  ·  %d 废料 + %d 玉" % [str(meta.get("short_name", "")), scrap_cost, jade_cost]


func _special_details_text(meta: Dictionary, scrap_cost: int) -> String:
	var power_line: String = str(meta.get("power_line", "")).strip_edges()
	var desc_text: String = SpecialBuildDrawer.strip_redundant_power_text(str(meta.get("desc_text", "")), power_line)
	var body_text: String = desc_text if power_line.is_empty() else ("%s\n%s" % [power_line, desc_text])
	return "%s（%s · %s）\n花费：%d 废料 + %d 奉纳玉\n%s" % [
		str(meta.get("full_title", "")), str(meta.get("size_text", "")), str(meta.get("cap_text", "")),
		scrap_cost, int(meta.get("jade_cost", 0)), body_text]


## 仅刷新标价文案与 meta（不触碰按钮状态/显隐）。
func _refresh_quote_labels_only() -> void:
	if _toolbar_row == null:
		return
	for mode_key: Variant in _tool_quote_specs.keys():
		var spec: Dictionary = _tool_quote_specs[mode_key] as Dictionary
		var btn: Button = _tool_buttons.get(mode_key, null) as Button
		if btn != null:
			var full_text: String = "%s%d%s" % [str(spec.get("prefix", "")), _quote_cost(int(spec.get("base", 0))), str(spec.get("suffix", ""))]
			if _tool_compact_texts.has(mode_key):
				_tool_full_texts[mode_key] = full_text
				btn.text = str(_tool_compact_texts[mode_key]) if _toolbar_compact_level >= 3 else full_text
			else:
				btn.text = full_text
	for bid_key: Variant in _furniture_quote_specs.keys():
		var fspec: Dictionary = _furniture_quote_specs[bid_key] as Dictionary
		var fbtn: Button = _furniture_buttons.get(bid_key, null) as Button
		if fbtn != null:
			var fquoted: int = _quote_cost(int(fspec.get("base", 0)))
			var fstate: String = _normal_furniture_state_text(bid_key as StringName, fspec, fquoted)
			var disp_name: String = str(fspec.get("short_title", ""))
			if disp_name != "":
				fbtn.text = "%s\n%s\n%d 废料" % [disp_name, fstate, fquoted]
			else:
				fbtn.text = "%s · %s%d" % [fstate, str(fspec.get("prefix", "")), fquoted]
	for bid_var: Variant in _special_furniture_meta.keys():
		var meta: Dictionary = _special_furniture_meta[bid_var] as Dictionary
		if not meta.has("scrap_base"):
			continue
		var quoted: int = _quote_cost(int(meta["scrap_base"]))
		meta["scrap_cost"] = quoted
		meta["base_label"] = _special_base_label(meta, quoted)
		meta["details"] = _special_details_text(meta, quoted)


## 刷新全部建造标价（工具栏 / 普通家具 / 特殊家具）。
func refresh_build_quotes() -> void:
	_refresh_quote_labels_only()
	if drawer != null:
		refresh_special_furniture_buttons()


## 普通家具状态字（优先级：已达上限 → 未解锁 → 材料不足 → 可建）。
func _normal_furniture_state_text(block_id: StringName, spec: Dictionary, quoted: int) -> String:
	var placed: int = _count_placed_block_on_grid(block_id)
	var max_n: int = int(spec.get("max_per_ship", 0))
	if max_n > 0 and placed >= max_n:
		return "已建 %d · 已达上限" % placed
	var req_flag: String = str(spec.get("required_flag", "")).strip_edges()
	if req_flag != "" and (_event_system == null or not _event_system.has_flag(req_flag)):
		return "未解锁"
	var affordable: bool = _economy.can_afford(quoted) if _economy != null else (_scrap >= quoted)
	if not affordable:
		return ("已建 %d · 材料不足" % placed) if placed else "材料不足"
	return ("已建 %d · 可建" % placed) if placed else "可建"


func _ensure_raw_furniture_entries() -> void:
	if not _raw_furniture_entries.is_empty():
		return
	var blocks_data: Dictionary = BlockCatalog.furniture_data()
	for list_key: String in ["blocks", "milestone_blocks"]:
		var raw_blocks: Variant = blocks_data.get(list_key, [])
		if raw_blocks is Array:
			for entry_var: Variant in raw_blocks as Array:
				if entry_var is Dictionary:
					var e: Dictionary = entry_var as Dictionary
					var eid: String = str(e.get("id", "")).strip_edges()
					if eid != "":
						_raw_furniture_entries[StringName(eid)] = e
	var m2_cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	for entry_var: Variant in m2_cfg.get("blocks_extra", []) as Array:
		if entry_var is Dictionary:
			var e2: Dictionary = entry_var as Dictionary
			var eid2: String = str(e2.get("id", "")).strip_edges()
			if eid2 != "" and not _raw_furniture_entries.has(StringName(eid2)):
				_raw_furniture_entries[StringName(eid2)] = e2


## 保留组内排序与分组查询。
func _classify_energy_group(_block_id: StringName, definition: BlockDefinition, entry: Dictionary) -> String:
	if (definition != null and definition.build_group == "fortress") or str(entry.get("build_group", "")).strip_edges() == "fortress":
		return ENERGY_GROUP_FORTRESS
	if definition != null and definition.enables_workshop_crafting:
		return ENERGY_GROUP_FORTRESS
	if definition != null and (definition.is_power_source or definition.interlock_reset_scope == "ship"):
		return ENERGY_GROUP_POWER
	if definition != null and definition.traits.has(FloodSystem.PUMP_TRAIT):
		return ENERGY_GROUP_DRAIN
	if bootstrap_traits_has_anti_slip(entry):
		return ENERGY_GROUP_DRAIN
	if definition != null and definition.passable and definition.speed_multiplier < 1.0:
		return ENERGY_GROUP_DRAIN
	return ENERGY_GROUP_MISC


## 组内优先序：能源供电首推初始主电闸（main_breaker 词条）；排水与防滑首推单格抽水泵，其次双联泵等，最后防滑垫。
func _energy_sort_priority(block_id: StringName) -> int:
	var def: BlockDefinition = _catalog.get(block_id) as BlockDefinition
	var group: String = str(_panel_group.get(block_id, ENERGY_GROUP_MISC))
	if group == ENERGY_GROUP_POWER:
		if def != null and def.traits.has(M2DeckOps.BREAKER_BOX_TRAIT):
			return 0
		return 1
	if group == ENERGY_GROUP_DRAIN:
		if def != null and def.traits.has(FloodSystem.PUMP_TRAIT):
			return 0
		return 2
	return 0


func _energy_sort_less(a: StringName, b: StringName) -> bool:
	var pa: int = _energy_sort_priority(a)
	var pb: int = _energy_sort_priority(b)
	if pa != pb:
		return pa < pb
	var da: BlockDefinition = _catalog.get(a) as BlockDefinition
	var db: BlockDefinition = _catalog.get(b) as BlockDefinition
	var sa: int = da.size.x if da != null else 99
	var sb: int = db.size.x if db != null else 99
	if sa != sb:
		return sa < sb
	return str(a) < str(b)


func bootstrap_traits_has_anti_slip(entry: Dictionary) -> bool:
	var raw: Variant = entry.get("traits", [])
	if raw is Array:
		for trait_name: Variant in raw as Array:
			var t: String = str(trait_name)
			if t == "anti_slip" or t == "flood_walkway":
				return true
	return false


func _quote_signature() -> String:
	if _economy == null or _toolbar_row == null:
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for mode_key: Variant in _tool_quote_specs.keys():
		parts.append(str(_quote_cost(int((_tool_quote_specs[mode_key] as Dictionary).get("base", 0)))))
	for bid_key: Variant in _furniture_quote_specs.keys():
		parts.append(str(_quote_cost(int((_furniture_quote_specs[bid_key] as Dictionary).get("base", 0)))))
	for bid_var: Variant in _special_furniture_meta.keys():
		var meta: Dictionary = _special_furniture_meta[bid_var] as Dictionary
		if meta.has("scrap_base"):
			parts.append(str(_quote_cost(int(meta["scrap_base"]))))
	return "|".join(parts)


## 共享修饰器变化导致报价变动时自动刷新 HUD 标价（每帧仅做轻量签名比较）。
func _sync_quotes_if_changed() -> void:
	var sig: String = _quote_signature()
	if sig == _last_quote_signature:
		return
	_last_quote_signature = sig
	refresh_build_quotes()


## 打开 M2 建造工具栏（白昼工具栏 + 废料显示）。
func enable_m2(config: Dictionary) -> void:
	if _toolbar_row != null:
		return
	var build: Dictionary = ConfigLoader.get_dict(config, "build")
	var cost_expand: int = ConfigLoader.get_int(build, "expand_deck_horizontal", 10)
	var cost_ladder: int = ConfigLoader.get_int(build, "build_ladder", 8)
	var cost_upper: int = ConfigLoader.get_int(build, "build_upper_deck", 12)
	var cost_platform: int = ConfigLoader.get_int(build, "build_platform", 3)

	_panel.offset_bottom = get_total_height()

	_toolbar_row = HBoxContainer.new()
	add_child(_toolbar_row)
	move_child(_toolbar_row, _event_modal.get_index())
	_toolbar_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_toolbar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_toolbar_row.offset_top = -TOOLBAR_HEIGHT
	_toolbar_row.offset_bottom = -4
	_toolbar_row.offset_left = ROW_SIDE_MARGIN
	_toolbar_row.offset_right = -ROW_SIDE_MARGIN
	_toolbar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toolbar_row.add_theme_constant_override("separation", TOOLBAR_SEPARATION)
	drawer = SpecialBuildDrawer.new()
	add_child(drawer)
	move_child(drawer, _event_modal.get_index())

	# 左侧建造菜单（方案 A）：收起态仅保留 1 枚主木牌按钮「设施建造」，展开后抽屉内置「通用 / 堡垒 / 船员」三页签。
	_build_menu_toggle_btn = _make_button("设施建造")
	_build_menu_toggle_btn.name = "BuildMenuToggle"
	_build_menu_toggle_btn.tooltip_text = "展开/收起设施建造抽屉（内置 通用 / 堡垒 / 船员 三页签，记住上次分类）"
	_build_menu_toggle_btn.pressed.connect(toggle_build_drawer)
	_build_menu_dot = ColorRect.new()
	_build_menu_dot.name = "BuildMenuDot"
	_build_menu_dot.color = Color(1.0, 0.82, 0.25, 1.0)
	_build_menu_dot.size = Vector2(6.0, 6.0)
	_build_menu_dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_build_menu_dot.offset_left = -8.0
	_build_menu_dot.offset_top = 3.0
	_build_menu_dot.offset_right = -2.0
	_build_menu_dot.offset_bottom = 9.0
	_build_menu_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_menu_dot.visible = false
	_build_menu_toggle_btn.add_child(_build_menu_dot)
	drawer.set_toggle_button(_build_menu_toggle_btn)

	_build_tab_energy_btn = _make_button("通用")
	_build_tab_energy_btn.name = "BuildTabEnergy"
	_build_tab_energy_btn.pressed.connect(func() -> void: set_build_tab("energy"))
	_build_tab_energy_btn.tooltip_text = "通用设施：基础配电箱、抽水泵、吸水垫与通用机关装饰（数字键 1–6 映射保留）"
	_build_tab_fortress_btn = _make_button("堡垒")
	_build_tab_fortress_btn.name = "BuildTabFortress"
	_build_tab_fortress_btn.pressed.connect(func() -> void: set_build_tab("fortress"))
	_build_tab_fortress_btn.tooltip_text = "海上堡垒：工坊、茶室、外挑台与重工防御设施"
	_build_tab_special_btn = _make_button("船员")
	_build_tab_special_btn.name = "BuildTabSpecial"
	_build_tab_special_btn.pressed.connect(func() -> void: set_build_tab("special"))
	_build_tab_special_btn.tooltip_text = "船员特色设施：各角色专属进化与奇观设施，在船船员的设施优先置顶"
	_special_tab_dot = ColorRect.new()
	_special_tab_dot.name = "SpecialTabDot"
	_special_tab_dot.color = Color(1.0, 0.82, 0.25, 1.0)
	_special_tab_dot.size = Vector2(6.0, 6.0)
	_special_tab_dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_special_tab_dot.offset_left = -7.0
	_special_tab_dot.offset_top = 2.0
	_special_tab_dot.offset_right = -1.0
	_special_tab_dot.offset_bottom = 8.0
	_special_tab_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_special_tab_dot.visible = false
	_build_tab_special_btn.add_child(_special_tab_dot)
	_energy_tab_dot = ColorRect.new()
	_energy_tab_dot.name = "EnergyTabDot"
	_energy_tab_dot.color = Color(1.0, 0.82, 0.25, 1.0)
	_energy_tab_dot.size = Vector2(6.0, 6.0)
	_energy_tab_dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_energy_tab_dot.offset_left = -7.0
	_energy_tab_dot.offset_top = 2.0
	_energy_tab_dot.offset_right = -1.0
	_energy_tab_dot.offset_bottom = 8.0
	_energy_tab_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_energy_tab_dot.visible = false
	_build_tab_energy_btn.add_child(_energy_tab_dot)
	drawer.set_entry_buttons(_build_tab_energy_btn, _build_tab_special_btn, _build_tab_fortress_btn)
	_build_tab_normal_btn = _build_tab_energy_btn
	_layout_build_drawer()

	var furniture_costs: Dictionary = ConfigLoader.get_dict(build, "furniture")
	var hull_config: Dictionary = ConfigLoader.get_dict(config, "hull")
	_repair_cost = ConfigLoader.get_int(hull_config, "hull_repair_cost", 10)

	_ensure_raw_furniture_entries()
	# 非船体设备（吸水垫 / 抽水泵 / 配电箱等）不再进入底部栏，改归左侧「能源与家具」面板；数字快捷键映射保留。
	var furniture_ids: Array = BuildController.selection_ids
	for index: int in range(furniture_ids.size()):
		var block_id: StringName = furniture_ids[index]
		var definition: BlockDefinition = BlockCatalog.get_definition(_catalog, block_id)
		if definition == null or definition.hide_from_build_bar:
			continue
		var name_text: String = definition.display_name
		if not definition.short_name.is_empty():
			name_text = definition.short_name
		var furniture_cost: int = ConfigLoader.get_int(furniture_costs, str(block_id), 0)
		var label_prefix: String = "%s · " % name_text
		var raw_entry: Dictionary = _raw_furniture_entries.get(block_id, {}) as Dictionary
		var spec: Dictionary = {
			"prefix": label_prefix,
			"short_title": name_text,
			"base": furniture_cost,
			"block_id": block_id,
			"max_per_ship": maxi(int(raw_entry.get("max_per_ship", raw_entry.get("max_count", 0))), 0),
			"required_flag": str(raw_entry.get("required_flag", "")).strip_edges(),
			"owner": &"",
		}
		_furniture_quote_specs[block_id] = spec
		var quoted: int = _quote_cost(furniture_cost)
		var state_text: String = _normal_furniture_state_text(block_id, spec, quoted)
		var button: Button = _make_button("%s\n%s\n%d 废料" % [name_text, state_text, quoted], "", 48)
		button.name = "Furniture_%s" % str(block_id)
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.set_meta("ukiyoe_build_card", true)
		var icon_tex: Texture2D = _resolve_block_icon(definition, block_id, 48)
		if icon_tex != null:
			button.icon = icon_tex
			button.expand_icon = true
			button.set_meta("icon_tex_path", icon_tex.resource_path)
		var tip_lines := PackedStringArray([definition.build_tooltip_text()])
		tip_lines.append("花费：%d 废料" % furniture_cost)
		tip_lines.append("左侧【能源与家具】 · 数字键 %d 快速选中" % (index + 1))
		button.tooltip_text = "\n".join(tip_lines)
		if index < BuildController.SELECTION_KEYS.size():
			UkiyoThemePack.attach_keycap(button, str(index + 1), "top_right", 6.0)
		button.pressed.connect(func() -> void:
			EventBus.block_selection_requested.emit(block_id)
			set_build_tab("normal"))
		_furniture_buttons[block_id] = button
		_panel_category[block_id] = "energy"
		_panel_group[block_id] = _classify_energy_group(block_id, definition, raw_entry)

	# 底部栏只保留船体骨架与编辑工具；实体键帽已挂于按钮左侧，按钮文字不再重复写快捷键。
	var key_labels: Array = BuildController.TOOL_KEY_LABELS
	var cost_partition: int = int(build.get("build_partition", 3))
	var cost_cantilever: int = ConfigLoader.get_int(build, "build_cantilever", 4)
	_add_quoted_tool_button("扩建", "起", cost_expand, BuildController.BuildMode.EXPAND_DECK, "hud_icon_floor")
	_tool_buttons[BuildController.BuildMode.EXPAND_DECK].tooltip_text = "扩建 [%s]：扩大甲板列数，同时解锁更多空余船员席位（起价 %d 废料）" % [key_labels[0], cost_expand]
	_add_quoted_tool_button("梯子", "", cost_ladder, BuildController.BuildMode.BUILD_LADDER, "hud_icon_ladder")
	_tool_buttons[BuildController.BuildMode.BUILD_LADDER].tooltip_text = "梯子 [%s]：连接上下楼层的垂直通道，供主角与同伴攀爬通行（%d 废料）" % [key_labels[1], cost_ladder]
	_add_quoted_tool_button("上层", "起", cost_upper, BuildController.BuildMode.BUILD_UPPER, "hud_icon_window")
	_tool_buttons[BuildController.BuildMode.BUILD_UPPER].tooltip_text = "上层 [%s]：在现有甲板之上加盖新一层舱室，扩展布局空间（起价 %d 废料）" % [key_labels[2], cost_upper]
	_add_tool_button("楼板", BuildController.BuildMode.TOGGLE_FLOOR, "hud_icon_floor")
	_tool_buttons[BuildController.BuildMode.TOGGLE_FLOOR].tooltip_text = "楼板 [%s]：拆开或补回上下舱之间的楼板，决定垂直通行与积水阻隔（免费切换）" % key_labels[3]
	_tool_full_texts[BuildController.BuildMode.TOGGLE_FLOOR] = "楼板"
	_tool_compact_texts[BuildController.BuildMode.TOGGLE_FLOOR] = "楼板"
	_add_quoted_tool_button("薄墙", "", cost_partition, BuildController.BuildMode.BUILD_PARTITION, "tool_partition")
	_tool_buttons[BuildController.BuildMode.BUILD_PARTITION].tooltip_text = "薄墙 [%s]：隔出水密分舱，限制单侧积水蔓延；人可通行，水不通过（%d 废料）" % [key_labels[5], cost_partition]
	_add_quoted_tool_button("平台", "", cost_platform, BuildController.BuildMode.BUILD_PLATFORM, "tool_platform")
	_tool_buttons[BuildController.BuildMode.BUILD_PLATFORM].tooltip_text = "平台 [%s]：在舱内架设高架平台，供角色站立与通行（%d 废料）；轻型 1×1 设施可放在平台上" % [key_labels[4], cost_platform]
	_add_quoted_tool_button("挑台", "", cost_cantilever, BuildController.BuildMode.CANTILEVER, "tool_cantilever")
	_tool_buttons[BuildController.BuildMode.CANTILEVER].tooltip_text = "挑台 [%s]：从船体外缘向外挑出的悬空甲板，不占室内分舱（%d 废料）" % [key_labels[7], cost_cantilever]
	_undo_button = _make_button("撤销", "hud_icon_undo", HUD_TOOLBAR_ICON_SIZE)
	_undo_button.name = "UndoButton"
	_undo_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_undo_button.pressed.connect(func() -> void: undo_requested.emit())
	UkiyoThemePack.attach_keycap(_undo_button, "Ctrl+Z", "left", 5.0)
	_toolbar_row.add_child(_undo_button)

	# 底栏右侧操作分区：用明显间距把【搬移】【拆除】【修补船体】从船体结构按钮与撤销中隔开。
	_add_toolbar_spacer(TOOLBAR_SECTION_SPACER, "ToolbarActionSpacer")
	_add_tool_button("搬移", BuildController.BuildMode.MOVE, "tool_move")
	_tool_buttons[BuildController.BuildMode.MOVE].tooltip_text = "搬移：原位重排已有设施与家具，零费，可 Ctrl+Z 撤销；[%s] 切换 / 右键取消 / 同格候选按 [Tab] 切换" % key_labels[8]
	_apply_move_button_style(_tool_buttons[BuildController.BuildMode.MOVE], false)
	_add_tool_button("拆除", BuildController.BuildMode.REMOVE, "tool_remove")
	_tool_buttons[BuildController.BuildMode.REMOVE].tooltip_text = "拆除 [%s]：拆除光标下的设施/结构；或白昼空手右键直接拆除，100%% 返还废料（设施/家具）" % key_labels[6]
	_apply_remove_button_style(_tool_buttons[BuildController.BuildMode.REMOVE], false)

	_repair_button = _make_button("修补船体 (%d)" % _repair_cost, "tool_repair", HUD_TOOLBAR_ICON_SIZE)
	_repair_button.name = "RepairButton"
	_repair_button.tooltip_text = "修补船体：消耗 %d 废料恢复 1 点船体" % _repair_cost
	_repair_button.pressed.connect(func() -> void: repair_requested.emit())
	_toolbar_row.add_child(_repair_button)
	for tool_idx: int in range(BuildController.TOOL_MODES.size()):
		var mode_key: int = int(BuildController.TOOL_MODES[tool_idx])
		var tbtn: Button = _tool_buttons.get(mode_key, null) as Button
		if tbtn != null and tool_idx < BuildController.TOOL_KEY_LABELS.size():
			UkiyoThemePack.attach_keycap(tbtn, str(BuildController.TOOL_KEY_LABELS[tool_idx]), "left", 5.0)
	# 记录全部底栏按钮的图标，窄屏紧凑时按级隐藏、回宽屏还原。
	for child: Node in _toolbar_row.get_children():
		if child is Button and (child as Button).icon != null:
			_toolbar_icon_backup[child] = (child as Button).icon
	_refresh_repair_button()
	_refresh_undo_button()
	_refresh_toolbar_highlights()
	_toolbar_layout_dirty = true
	_ensure_toolbar_layout_for_viewport(true)
	_build_special_furniture_row(furniture_costs)
	refresh_special_furniture_buttons()


## 底栏分区占位（仅拉出视觉间距，不拦截鼠标、不计入 Button 列表）。
func _add_toolbar_spacer(width: float, node_name: String) -> Control:
	var spacer := Control.new()
	spacer.name = node_name
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.custom_minimum_size = Vector2(width, 0.0)
	spacer.size_flags_vertical = Control.SIZE_FILL
	_toolbar_row.add_child(spacer)
	return spacer


## 主推进按钮（进入黑夜 / 下一天）：浮世绘朱红底 + 亮金描边 + 白色粗体字，明显区别于深蓝常规按钮。
func _apply_main_cta_style() -> void:
	if _main_button == null:
		return
	_main_cta_font = UkiyoThemePack.get_font_bold()
	_main_button_styles.clear()
	UkiyoThemePack.apply_cinnabar_button(_main_button, 18.0, 2.0)
	_main_button.set_meta("ukiyoe_primary_action", true)


## 底栏【拆除[X]】：暗铁/锈红警示色调，选中时进一步提亮，和普通深蓝建材按钮拉开差异。
func _apply_remove_button_style(button: Button, active: bool) -> void:
	if button == null:
		return
	UkiyoThemePack.apply_wood_button_variant(button, "active" if active else "danger", _toolbar_margin_x, BUTTON_MARGIN_Y)


## 底栏【搬移[M]】：常态青瓷深绿/青蓝底 + 青蓝描边；选中态提亮为明亮青瓷/湖蓝 + 亮青描边，白字。
func _apply_move_button_style(button: Button, active: bool) -> void:
	if button == null:
		return
	UkiyoThemePack.apply_wood_button_variant(button, "active" if active else "", _toolbar_margin_x, BUTTON_MARGIN_Y)


## 底栏【修补船体】：受损且废料足够时暖金/工具橙高亮；满血或不可修时保持低调常态。
func _apply_repair_button_style(ready: bool) -> void:
	if _repair_button == null:
		return
	_repair_button_styles.clear()
	UkiyoThemePack.apply_wood_button_variant(_repair_button, "repair_ready" if ready else "", _toolbar_margin_x, BUTTON_MARGIN_Y)


## 主推进按钮白昼呼吸边框 + 修补按钮就绪轻呼吸（只改描边色，不改布局/尺寸）。
func _tick_core_button_pulses(delta: float) -> void:
	var day_phase: bool = _phase == GameCycle.Phase.DAY
	if _main_button != null and not _main_button_styles.is_empty():
		if day_phase and _main_button.visible:
			_main_button_pulse_time = fmod(_main_button_pulse_time + maxf(delta, 0.0), TAU)
			var glow: float = 0.5 + 0.5 * sin(_main_button_pulse_time * 2.6)
			var border_col: Color = MAIN_CTA_BORDER.lerp(MAIN_CTA_BORDER_PEAK, glow)
			for box: StyleBoxFlat in _main_button_styles:
				box.border_color = border_col
		else:
			_main_button_pulse_time = 0.0
			for box: StyleBoxFlat in _main_button_styles:
				box.border_color = MAIN_CTA_BORDER
	if _repair_button != null and not _repair_button_styles.is_empty():
		if is_repair_prompt_active():
			_repair_button_pulse_time = fmod(_repair_button_pulse_time + maxf(delta, 0.0), TAU)
			var repair_glow: float = 0.5 + 0.5 * sin(_repair_button_pulse_time * 3.0)
			var repair_border: Color = REPAIR_READY_BORDER.lerp(REPAIR_READY_BORDER_PEAK, repair_glow)
			for box: StyleBoxFlat in _repair_button_styles:
				box.border_color = repair_border
		else:
			_repair_button_pulse_time = 0.0
			for box: StyleBoxFlat in _repair_button_styles:
				box.border_color = REPAIR_IDLE_BORDER


## 带报价的建造工具按钮：记录原价基准，标价由 quote_build_cost 生成（快捷键已由实体键帽呈现）。
func _add_quoted_tool_button(prefix: String, suffix: String, base_cost: int, mode: int, icon_key: String = "") -> void:
	_tool_quote_specs[mode] = {"prefix": prefix, "suffix": suffix, "base": base_cost}
	var full_text: String = "%s%d%s" % [prefix, _quote_cost(base_cost), suffix]
	_add_tool_button(full_text, mode, icon_key)
	_tool_full_texts[mode] = full_text
	_tool_compact_texts[mode] = prefix


func _add_tool_button(text: String, mode: int, icon_key: String = "") -> void:
	var button: Button = _make_button(text, icon_key, HUD_TOOLBAR_ICON_SIZE)
	_tool_buttons[mode] = button
	if mode == BuildController.BuildMode.REMOVE:
		button.pressed.connect(func() -> void:
			var next_mode: int = BuildController.BuildMode.NONE \
				if _current_build_mode == BuildController.BuildMode.REMOVE \
				else BuildController.BuildMode.REMOVE
			EventBus.build_mode_changed.emit(next_mode)
		)
	else:
		button.pressed.connect(func() -> void: EventBus.build_mode_changed.emit(mode))
	_toolbar_row.add_child(button)


## 家具选择按钮：只发请求信号，由建造交互层决定能不能选。
func _add_furniture_button(text: String, block_id: StringName, icon_key: String = "") -> void:
	var button: Button = _make_button(text, icon_key, HUD_TOOLBAR_ICON_SIZE)
	_furniture_buttons[block_id] = button
	button.pressed.connect(func() -> void: EventBus.block_selection_requested.emit(block_id))
	_toolbar_row.add_child(button)


func _make_button(text: String, icon_key: String = "", icon_px: int = HUD_TOOLBAR_ICON_SIZE) -> Button:
	var button: Button = UkiyoTooltipButton.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.theme_type_variation = &"HudToolbarButton"
	if icon_key != "":
		var icon_tex: Texture2D = _get_hud_icon(icon_key)
		if icon_tex != null:
			button.icon = icon_tex
			button.expand_icon = true
			button.add_theme_constant_override("icon_max_width", icon_px)
			button.add_theme_constant_override("h_separation", 1)
			if not icon_key.begins_with("tool_"):
				_hud_icons[icon_key] = icon_tex
	_apply_compact_style(button)
	return button


## 收紧按钮的内容内边距：五个状态全部覆盖，否则最小尺寸仍按默认样式算。
func _apply_compact_style(
	button: Button,
	highlighted: bool = false,
	highlight_bg: Color = Color(0.20, 0.38, 0.58, 1.0),
	margin_x: float = -1.0
) -> void:
	if button == null:
		return
	if bool(button.get_meta("ukiyoe_build_card", false)):
		var pad_l: float = float(button.get_meta("ukiyoe_card_pad_left", 70.0))
		var pad_r: float = float(button.get_meta("ukiyoe_card_pad_right", 14.0))
		UkiyoThemePack.apply_wood_button_variant(
			button, "active" if highlighted else "card", 12.0, 6.0, false, pad_l, pad_r
		)
		return
	var mx: float = BUTTON_MARGIN_X if margin_x < 0.0 else margin_x
	UkiyoThemePack.apply_wood_button_variant(button, "active" if highlighted else "", mx, BUTTON_MARGIN_Y)
	if not highlighted:
		button.add_theme_color_override("font_color", UkiyoThemePack.PAPER_TEXT)


## 顶部状态栏当前需要的最小宽度（自检用：必须小于视口宽度）。
func get_status_row_min_width() -> float:
	if _row == null:
		return 0.0
	return _row.get_combined_minimum_size().x


## 建造工具栏当前需要的最小宽度（自检用：必须小于视口宽度）。
func get_toolbar_min_width() -> float:
	if _toolbar_row == null:
		return 0.0
	_ensure_toolbar_layout_for_viewport()
	return _toolbar_row.get_combined_minimum_size().x


## 当前逻辑视口宽度（headless 测试与实机一致取可见矩形宽度）。
func _toolbar_viewport_width() -> float:
	if is_inside_tree() and get_viewport() != null:
		return get_viewport().get_visible_rect().size.x
	return 1280.0


## 底栏可用宽度：视口宽度减去左右各 ROW_SIDE_MARGIN。
func _available_toolbar_width() -> float:
	return maxf(_toolbar_viewport_width() - ROW_SIDE_MARGIN * 2.0, 1.0)


## 第 19 棒窄屏紧凑策略：Level 0 完整展示；Level 1 压按钮间距/水平内边距；
## Level 2 再隐藏图标；Level 3 仍不足才把结构工具压成「短名·快捷键」（完整名称与报价留在悬停说明）。
## 只在窗口宽度变化或文案/标价刷新（dirty）时重算，恢复宽屏自动回到 Level 0。
func _ensure_toolbar_layout_for_viewport(force: bool = false) -> void:
	if _toolbar_row == null:
		return
	var vp_width: float = _toolbar_viewport_width()
	if not force and not _toolbar_layout_dirty and _toolbar_compact_level >= 0 and is_equal_approx(vp_width, _toolbar_layout_width):
		return
	_toolbar_layout_width = vp_width
	var avail: float = _available_toolbar_width()
	_apply_toolbar_compact_level(0)
	var chosen: int = 0
	if _toolbar_row.get_combined_minimum_size().x > avail + 0.01:
		chosen = 1
		_apply_toolbar_compact_level(1)
		if _toolbar_row.get_combined_minimum_size().x > avail + 0.01:
			chosen = 2
			_apply_toolbar_compact_level(2)
			if _toolbar_row.get_combined_minimum_size().x > avail + 0.01:
				chosen = 3
				_apply_toolbar_compact_level(3)
	_toolbar_compact_level = chosen
	_toolbar_layout_dirty = false


## 按紧凑等级重设底栏间距、内边距、图标与结构工具文案，并重刷按钮样式。
func _apply_toolbar_compact_level(level: int) -> void:
	if _toolbar_row == null:
		return
	var sep: int = TOOLBAR_SEPARATION
	if level == 1 or level == 2:
		sep = TOOLBAR_COMPACT_SEP
	elif level >= 3:
		sep = TOOLBAR_TIGHT_SEP
	_toolbar_row.add_theme_constant_override("separation", sep)
	if level <= 0:
		_toolbar_margin_x = BUTTON_MARGIN_X
	elif level <= 2:
		_toolbar_margin_x = TOOLBAR_COMPACT_MARGIN_X
	else:
		_toolbar_margin_x = TOOLBAR_TIGHT_MARGIN_X
	var show_icons: bool = level <= 1
	for mode_key: Variant in _tool_compact_texts.keys():
		var btn: Button = _tool_buttons.get(mode_key, null) as Button
		if btn == null or not is_instance_valid(btn):
			continue
		if level >= 3:
			btn.text = str(_tool_compact_texts[mode_key])
		else:
			btn.text = str(_tool_full_texts.get(mode_key, btn.text))
	for btn_key: Variant in _toolbar_icon_backup.keys():
		var ibtn: Button = btn_key as Button
		if ibtn == null or not is_instance_valid(ibtn):
			continue
		ibtn.icon = (_toolbar_icon_backup[btn_key] as Texture2D) if show_icons else null
	_refresh_toolbar_highlights()
	_refresh_undo_button()
	_refresh_repair_button()


## 底栏紧凑等级（自检用）。
func get_toolbar_compact_level() -> int:
	_ensure_toolbar_layout_for_viewport()
	return _toolbar_compact_level


## 每帧轻量检查：仅在宽度变化或文案刷新后重算紧凑等级。
func _refresh_toolbar_compact_if_needed() -> void:
	if _toolbar_row == null:
		return
	if not _toolbar_layout_dirty and is_equal_approx(_toolbar_viewport_width(), _toolbar_layout_width) and _toolbar_compact_level >= 0:
		return
	_ensure_toolbar_layout_for_viewport()


## 修船按钮当前文本（自检用）。
func get_repair_button_text() -> String:
	if _repair_button == null:
		return ""
	return _repair_button.text


## 修船按钮右边缘的全局 x 坐标（自检用：必须落在视口宽度之内）。
func get_repair_button_right_edge() -> float:
	if _repair_button == null:
		return 0.0
	return _repair_button.get_global_rect().end.x


## 修船按钮的全局矩形（自检用：必须完整落在视口内）。
func get_repair_button_rect() -> Rect2:
	if _repair_button == null:
		return Rect2()
	return _repair_button.get_global_rect()


## 顶部状态栏最右侧主按钮右边缘的全局 x 坐标（自检用）。
func get_main_button_right_edge() -> float:
	if _main_button == null:
		return 0.0
	return _main_button.get_global_rect().end.x


## 主推进按钮引用（自检用）。
func get_main_phase_button() -> Button:
	return _main_button


## 修补船体按钮引用（自检用）。
func get_repair_button() -> Button:
	return _repair_button


## 修补船体“就绪提示”状态：白昼、船体受损且废料足够。
func is_repair_prompt_active() -> bool:
	return _phase == GameCycle.Phase.DAY and _hull_max > 0 and _hull < _hull_max and _scrap >= _repair_cost


## 底栏分区占位节点（自检用）。
func get_toolbar_action_spacer() -> Control:
	if _toolbar_row == null:
		return null
	return _toolbar_row.get_node_or_null("ToolbarActionSpacer") as Control


## 修船按钮可用性：只有白昼、船体未满、废料够时才亮。
func _refresh_repair_button() -> void:
	if _repair_button == null:
		return
	var can_repair: bool = is_repair_prompt_active()
	_repair_button.disabled = not can_repair
	_apply_repair_button_style(can_repair)
	if _hull >= _hull_max:
		_repair_button.tooltip_text = "船体已满，无需修补"
	elif _scrap < _repair_cost:
		_repair_button.tooltip_text = "废料不足（需要 %d）" % _repair_cost
	elif _phase != GameCycle.Phase.DAY:
		_repair_button.tooltip_text = "只有白昼可以修补船体"
	else:
		_repair_button.tooltip_text = "消耗 %d 废料恢复 1 点船体" % _repair_cost


## 修船按钮当前是否可用（自检与调试用）。
func is_repair_enabled() -> bool:
	return _repair_button != null and not _repair_button.disabled


func _process(delta: float) -> void:
	refresh_summary_bar()
	_refresh_pause_stamp_layout()
	_refresh_timer_label()
	if _crew_strip != null and _crew_strip.visible:
		_crew_strip.refresh_status_dots()
	_tick_weather_warning(delta)
	_sync_weather_lookout_hint()
	refresh_command_bar()
	_tick_command_feedback(delta)
	_tick_artwork_toast(delta)
	_tick_breach_notice(delta)
	_sync_quotes_if_changed()
	_tick_core_button_pulses(delta)
	_refresh_toolbar_compact_if_needed()


## 轻量非模态 Toast：非首次获得名作时无打断提示，不占模态锁、不拦输入。
func show_artwork_toast(message: String, duration: float = 4.5) -> void:
	if _artwork_toast_panel == null:
		_build_artwork_toast()
	_artwork_toast_message = message
	_artwork_toast_timer = maxf(duration, 0.1)
	if _artwork_toast_label != null:
		_artwork_toast_label.set_semantic_text(message, &"dark")
	if _artwork_toast_panel != null:
		_artwork_toast_panel.modulate.a = 1.0
		_artwork_toast_panel.visible = true


func get_artwork_toast_text() -> String:
	return _artwork_toast_message


func is_artwork_toast_visible() -> bool:
	return _artwork_toast_panel != null and _artwork_toast_panel.visible


func get_artwork_gallery_button() -> Button:
	return _artwork_gallery_button


func set_artwork_visitor_highlight(available: bool, hint: String = "") -> void:
	if _artwork_gallery_button == null:
		return
	if available:
		UkiyoThemePack.apply_wood_button_variant(_artwork_gallery_button, "active", 18.0, 2.0)
		_artwork_gallery_button.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT)
		_artwork_gallery_button.tooltip_text = "名作图鉴 · 有客来访" if hint == "" else "名作图鉴 · " + hint
	else:
		UkiyoThemePack.apply_wood_button(_artwork_gallery_button, 18.0, 2.0)
		_artwork_gallery_button.tooltip_text = "查看已发现与未发现的名作收藏"


func _build_artwork_toast() -> void:
	if _artwork_toast_panel != null:
		return
	_artwork_toast_panel = PanelContainer.new()
	_artwork_toast_panel.name = "ArtworkToast"
	_artwork_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_artwork_toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_artwork_toast_panel.offset_left = -300
	_artwork_toast_panel.offset_right = 300
	_artwork_toast_panel.offset_top = -126
	_artwork_toast_panel.offset_bottom = -82
	UkiyoThemePack.apply_cedar_bar(_artwork_toast_panel, Vector4(14.0, 8.0, 14.0, 8.0))
	_artwork_toast_label = UkiyoRichLabel.new()
	_artwork_toast_label.name = "ArtworkToastLabel"
	_artwork_toast_label.set_text_variation(&"SubheadingLabel")
	_artwork_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_artwork_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_artwork_toast_label.add_theme_color_override("default_color", Color("ffe0a6"))
	_artwork_toast_panel.add_child(_artwork_toast_label)
	_artwork_toast_panel.visible = false
	add_child(_artwork_toast_panel)
	if _event_modal != null:
		move_child(_artwork_toast_panel, _event_modal.get_index())


func _tick_artwork_toast(delta: float) -> void:
	if _artwork_toast_panel == null or not _artwork_toast_panel.visible:
		return
	_artwork_toast_timer = maxf(_artwork_toast_timer - delta, 0.0)
	if _artwork_toast_timer <= 0.0:
		_artwork_toast_panel.visible = false
		_artwork_toast_message = ""
	elif _artwork_toast_timer < 0.5:
		_artwork_toast_panel.modulate.a = _artwork_toast_timer / 0.5


## 状态栏当前显示的文本（自检与调试用）。
func get_status_text() -> String:
	if _status_label == null:
		return ""
	return _status_label.text


## 白昼选中标签当前是否可见（夜间应隐藏）。
func is_selection_label_visible() -> bool:
	return _selection_label != null and _selection_label.visible


## 白昼选中标签当前文本。
func get_selection_text() -> String:
	return _selection_label.text if _selection_label != null else ""


## 绑定危机管理器（用于在黑夜顶栏展示简洁危机与压力概览）。
func bind_hazard_manager(hazards: HazardManager) -> void:
	_hazard_manager = hazards
	_refresh_status()


## 当前锁存的夜间战报文本（自检与调试用）。
func get_report_text() -> String:
	return _report_text


## 废料余额显示（自检与调试用）。
func get_scrap_text() -> String:
	if _scrap_label == null:
		return ""
	return _scrap_label.text


## 奉纳玉余额显示（自检与调试用）。
func get_spirit_jade_text() -> String:
	if _spirit_jade_label == null:
		return ""
	return _spirit_jade_label.text


## 船体血量显示（自检与调试用）。
func get_hull_text() -> String:
	if _hull_label == null:
		return ""
	return _hull_label.text


## 主按钮当前文案（自检与调试用）。
func get_main_button_text() -> String:
	if _main_button == null:
		return ""
	return _main_button.text


func _make_label(text: String, use_bold: bool = false, color: Color = UkiyoThemePack.PAPER_TEXT) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.theme_type_variation = &"HudStatusLabel"
	UkiyoThemePack.apply_dark_label(label, color, use_bold)
	return label


func _load_hud_art() -> void:
	if _art_lib != null:
		return
	_art_lib = CrewArtLibrary.new()
	_art_lib.load_from_manifest()


func _get_hud_icon(key: String) -> Texture2D:
	if _art_lib == null:
		_load_hud_art()
	var tex: Texture2D = _art_lib.get_texture(key) if _art_lib != null else null
	if tex != null:
		return tex
	if key.begins_with("tool_"):
		return _make_procedural_icon(key)
	return null


## 简洁程序图标（18×18 像素绘制，不新增外部美术资产）：平台 / 挑台 / 拆除 / 修补 / 通用块。
func _make_procedural_icon(key: String) -> Texture2D:
	if _procedural_icons.has(key):
		return _procedural_icons[key] as Texture2D
	var size: int = 18
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	match key:
		"tool_platform":
			for y: int in range(7, 11):
				for x: int in range(2, 16):
					img.set_pixel(x, y, Color(0.78, 0.58, 0.34, 1.0))
			for y: int in range(11, 16):
				for x: int in [4, 5, 12, 13]:
					img.set_pixel(x, y, Color(0.55, 0.42, 0.26, 1.0))
		"tool_cantilever":
			for y: int in range(3, 16):
				for x: int in range(2, 4):
					img.set_pixel(x, y, Color(0.45, 0.36, 0.28, 1.0))
			for y: int in range(6, 10):
				for x: int in range(4, 16):
					img.set_pixel(x, y, Color(0.80, 0.60, 0.36, 1.0))
			for i: int in range(0, 6):
				var bx: int = 4 + i
				var by: int = 15 - i
				if bx >= 0 and bx < size and by >= 0 and by < size:
					img.set_pixel(bx, by, Color(0.62, 0.48, 0.30, 1.0))
		"tool_partition":
			for y: int in range(2, 16):
				if y % 3 == 0:
					continue
				for x: int in [7, 8, 9, 10]:
					img.set_pixel(x, y, Color(0.78, 0.74, 0.62, 1.0))
		"tool_remove":
			for i: int in range(15):
				for t: int in range(2):
					var a: int = 4 + i + t
					if a >= 0 and a < size:
						if 3 + i < size:
							img.set_pixel(a, 3 + i, Color(0.96, 0.32, 0.28, 1.0))
						if 14 - i >= 0:
							img.set_pixel(a, 14 - i, Color(0.96, 0.32, 0.28, 1.0))
		"tool_repair":
			for y: int in range(7, 11):
				for x: int in range(3, 15):
					img.set_pixel(x, y, Color(0.45, 0.92, 0.55, 1.0))
			for y: int in range(3, 15):
				for x: int in range(7, 11):
					img.set_pixel(x, y, Color(0.45, 0.92, 0.55, 1.0))
		"tool_move":
			# 四向搬移箭头：青瓷浅色十字 + 上下左右四枚阶梯箭头尖。
			var move_col: Color = Color(0.72, 0.93, 0.86, 1.0)
			for i: int in range(4, 14):
				img.set_pixel(i, 8, move_col)
				img.set_pixel(i, 9, move_col)
				img.set_pixel(8, i, move_col)
				img.set_pixel(9, i, move_col)
			for k: int in range(4):
				for off: int in range(-k, k + 1):
					# 左 / 右箭头尖
					var lx: int = 4 - k
					var rx: int = 13 + k
					var ly: int = clamp(8 + off, 0, size - 1)
					if off >= -k and off <= k:
						img.set_pixel(lx, clamp(ly, 0, size - 1), move_col)
						img.set_pixel(rx, clamp(ly, 0, size - 1), move_col)
					# 上 / 下箭头尖
					var ty: int = 4 - k
					var by: int = 13 + k
					var tx: int = clamp(8 + off, 0, size - 1)
					img.set_pixel(tx, clamp(ty, 0, size - 1), move_col)
					img.set_pixel(tx, clamp(by, 0, size - 1), move_col)
		_:
			for y: int in range(4, 14):
				for x: int in range(4, 14):
					img.set_pixel(x, y, Color(0.66, 0.70, 0.78, 1.0))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_procedural_icons[key] = tex
	return tex


func _make_paper_panel_style(
	modulate_col: Color,
	margin_x: float = HUD_PAPER_MARGIN_PX,
	margin_y: float = HUD_PAPER_MARGIN_PX,
	content_margins: Vector4 = Vector4.ZERO
) -> StyleBox:
	var paper_tex: Texture2D = _get_hud_icon(HUD_PAPER_KEY)
	if paper_tex != null:
		var sb: StyleBoxTexture = StyleBoxTexture.new()
		sb.texture = paper_tex
		sb.texture_margin_left = margin_x
		sb.texture_margin_top = margin_y
		sb.texture_margin_right = margin_x
		sb.texture_margin_bottom = margin_y
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.modulate_color = modulate_col
		sb.content_margin_left = content_margins.x
		sb.content_margin_top = content_margins.y
		sb.content_margin_right = content_margins.z
		sb.content_margin_bottom = content_margins.w
		return sb
	var fallback: StyleBoxFlat = StyleBoxFlat.new()
	fallback.bg_color = modulate_col
	fallback.set_corner_radius_all(0)
	fallback.content_margin_left = content_margins.x
	fallback.content_margin_top = content_margins.y
	fallback.content_margin_right = content_margins.z
	fallback.content_margin_bottom = content_margins.w
	return fallback


func _apply_main_panel_style() -> void:
	if _panel == null:
		return
	UkiyoThemePack.apply_cedar_bar(_panel, Vector4(12.0, 2.0, 12.0, 2.0), Color(0.92, 0.88, 0.82, 0.97), 2)


func _wrap_label_with_icon(label: Label, icon_key: String, icon_px: int = HUD_ICON_SIZE) -> Control:
	var tex: Texture2D = _get_hud_icon(icon_key)
	if tex == null:
		return label
	_hud_icons[icon_key] = tex
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.name = "Icon_" + icon_key
	icon_rect.texture = tex
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.custom_minimum_size = Vector2(float(icon_px), float(icon_px))
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon_rect)
	box.add_child(label)
	return box


func _wrap_label_with_ukiyoe_icon(label: Label, icon_name: String, legacy_hud_key: String = "") -> Control:
	if legacy_hud_key != "":
		var legacy_tex: Texture2D = _get_hud_icon(legacy_hud_key)
		if legacy_tex != null:
			_hud_icons[legacy_hud_key] = legacy_tex
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 3)
	var icon_rect: TextureRect = UkiyoThemePack.make_icon_rect(icon_name, HUD_ICON_SIZE)
	if icon_rect.texture != null:
		_ukiyoe_resource_icons[icon_name] = icon_rect
		box.add_child(icon_rect)
	box.add_child(label)
	return box


func has_ukiyoe_resource_icon(icon_name: String) -> bool:
	var rect: TextureRect = _ukiyoe_resource_icons.get(icon_name, null) as TextureRect
	return rect != null and is_instance_valid(rect) and rect.texture != null


func get_ukiyoe_resource_icon(icon_name: String) -> TextureRect:
	return _ukiyoe_resource_icons.get(icon_name, null) as TextureRect


func has_paper_panel_style() -> bool:
	return _panel != null and (_panel.get_theme_stylebox("panel") is StyleBoxTexture)


func has_hud_icon(icon_key: String) -> bool:
	return _hud_icons.has(icon_key) and _hud_icons[icon_key] != null


func get_hud_icon_count() -> int:
	return _hud_icons.size()


func _on_day_started(day_index: int) -> void:
	_day_label.text = "第 %d 天" % day_index


func _on_phase_changed(new_phase: int, _previous_phase: int) -> void:
	_phase = new_phase
	_phase_label.text = _phase_text(new_phase)
	# 进入黑夜/结算自动收起左侧两张建造面板与白昼船员派遣条。
	if new_phase != GameCycle.Phase.DAY:
		_active_build_tab = "normal"
		if drawer != null:
			drawer.set_active_tab("normal")
		if _guide_overlay != null and _guide_overlay.visible:
			close_gameplay_guide()
		if is_crew_dispatch_open():
			close_crew_dispatch()
	_update_main_button_text()
	if new_phase != GameCycle.Phase.SUMMARY:
		_dawn_summary_active = false
		_dawn_summary_text = ""
		_dawn_crew_summary_text = ""
		_dawn_flood_damaged = false
		_dawn_recruit_notice_text = ""
		_dawn_jade_reward_text = ""
		_dawn_salvage_text = ""
		_dawn_details = ""
	refresh_special_furniture_buttons()
	if new_phase != GameCycle.Phase.NIGHT:
		_space_warning_items.clear()
		_space_local_remaining.clear()
		if _space_warning_panel != null:
			_space_warning_panel.visible = false
		_layout_weather_badge()
	if new_phase == GameCycle.Phase.DAY:
		# 新的一天开始：清掉昨天的战报与提示。
		_report_text = ""
		_report_active = false
		_hint_text = ""
		_clear_weather_warning()
	elif new_phase == GameCycle.Phase.NIGHT:
		# 入夜清掉白昼残留建造提示，避免“无法放置：xxx”串到黑夜顶栏。
		_hint_text = ""
	else:
		# SUMMARY 阶段同样清空并隐藏白昼建造提示，消除黎明结算时顶栏拥挤。
		_hint_text = ""
		_clear_weather_warning()
	_refresh_status()
	_refresh_repair_button()
	_refresh_undo_button()
	_refresh_alert()


func _on_selection_changed(block_id: StringName) -> void:
	set_selected_block(block_id)


## 直接设置当前选中方块的显示（用于 HUD 晚于建造交互创建时的初始化补偿）。
func set_selected_block(block_id: StringName) -> void:
	_current_selected_block = block_id
	_refresh_selection_label()
	_refresh_toolbar_highlights()


## 第 19 棒：顶栏第二行「选中」统一刷新 — 搬移工具激活时同步显示搬移状态，不再误显「选中：无」。
func _refresh_selection_label() -> void:
	if _selection_label == null:
		return
	if _current_build_mode == BuildController.BuildMode.MOVE:
		_selection_label.text = _move_selection_text()
		return
	var definition: BlockDefinition = BlockCatalog.get_definition(_catalog, _current_selected_block)
	if definition == null:
		_selection_label.text = "选中：无"
		return
	_selection_label.text = "选中：%s" % definition.describe()


func _move_selection_text() -> String:
	var hint: String = _move_hint_text
	var prefix: String = "搬移："
	var tail_marker: String = " · 左键放下"
	var tail_index: int = hint.find(tail_marker)
	if hint.begins_with(prefix) and tail_index > prefix.length():
		var name_text: String = hint.substr(prefix.length(), tail_index - prefix.length()).strip_edges()
		if name_text != "" and not name_text.begins_with("左键点选") and not name_text.begins_with("已锁定"):
			return "选中：搬移 · %s%s" % [name_text, _find_move_occupant_size_text(name_text)]
	return "选中：搬移工具"


func _find_move_occupant_size_text(display_name: String) -> String:
	if _grid == null or display_name == "":
		return ""
	for occ: GridModel.Occupant in _grid.get_all_occupants():
		var card: BlockDefinition = BlockCatalog.get_definition(_catalog, occ.block_type)
		var raw: String = card.display_name if card != null and card.display_name != "" else str(occ.block_type)
		# 与 BuildController._move_display_name 同口径（超 16 字截 15 字 + 省略号）。
		var shown: String = raw
		if raw.length() > 16:
			shown = raw.substr(0, 15) + "…"
		if shown == display_name:
			return " (%d×%d)" % [occ.size.x, occ.size.y]
	return ""


func _on_build_mode_changed(mode: int) -> void:
	_current_build_mode = mode
	if mode != BuildController.BuildMode.MOVE:
		_move_hint_text = ""
		_move_preview_state = BuildController.PreviewState.OK
	if drawer != null and _phase == GameCycle.Phase.DAY:
		drawer.visible = true
	_refresh_selection_label()
	_refresh_toolbar_highlights()


## 第 19 棒：BuildController 广播的搬移提示（锁定 / 拿起 / 放下 / 已搬移）。
func _on_move_hint_changed(text: String) -> void:
	_move_hint_text = text
	_refresh_selection_label()
	if _phase != GameCycle.Phase.DAY or _report_active:
		return
	if _current_build_mode != BuildController.BuildMode.MOVE:
		return
	if _move_preview_state == BuildController.PreviewState.BAD and _hint_text.begins_with("无法搬移"):
		return
	if text.is_empty():
		_hint_text = _access_warning_text
	else:
		_hint_text = text
	_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_refresh_status()


## 第 19 棒：当前处于搬移模式时，状态栏优先显示搬移/落点提示。
func is_move_mode_active_in_hud() -> bool:
	return _current_build_mode == BuildController.BuildMode.MOVE


func get_move_button() -> Button:
	return _tool_buttons.get(BuildController.BuildMode.MOVE, null) as Button


func is_move_button_highlighted() -> bool:
	return is_tool_button_highlighted(BuildController.BuildMode.MOVE)


func get_move_hint_text() -> String:
	return _move_hint_text


## 场景初始化/读档后同步当前工具态显示（不改玩法状态）。
func sync_build_mode(mode: int) -> void:
	_on_build_mode_changed(mode)


func _refresh_toolbar_highlights() -> void:
	for mode_key: Variant in _tool_buttons.keys():
		var m: int = int(mode_key)
		var btn: Button = _tool_buttons[mode_key] as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var active: bool = (_current_build_mode == m)
		if m == BuildController.BuildMode.REMOVE:
			_apply_remove_button_style(btn, active)
			continue
		if m == BuildController.BuildMode.MOVE:
			_apply_move_button_style(btn, active)
			continue
		var bg: Color = Color(0.20, 0.38, 0.58, 1.0)
		_apply_compact_style(btn, active, bg, _toolbar_margin_x)
	for id_key: Variant in _furniture_buttons.keys():
		var bid: StringName = id_key as StringName
		var fbtn: Button = _furniture_buttons[id_key] as Button
		if fbtn == null or not is_instance_valid(fbtn):
			continue
		var factive: bool = (_current_build_mode == BuildController.BuildMode.FURNITURE and _current_selected_block == bid)
		_apply_compact_style(fbtn, factive, Color(0.20, 0.38, 0.58, 1.0))


func is_tool_button_highlighted(mode: int) -> bool:
	return _tool_buttons.has(mode) and _current_build_mode == mode


func is_remove_button_highlighted() -> bool:
	return is_tool_button_highlighted(BuildController.BuildMode.REMOVE)


func get_remove_button() -> Button:
	return _tool_buttons.get(BuildController.BuildMode.REMOVE, null) as Button


## 绑定白昼建造撤销栈（同步可撤销步数、按钮可用态与已撤销轻提示）。
func bind_undo_stack(stack: BuildUndoStack) -> void:
	_unbind_undo_stack()
	_undo_stack = stack
	if _undo_stack != null:
		_undo_stack.stack_changed.connect(_on_undo_stack_changed)
		_undo_stack.undo_executed.connect(_on_undo_executed)
		_undo_count = _undo_stack.get_count()
		_undo_latest_label = _undo_stack.get_latest_label()
	else:
		_undo_count = 0
		_undo_latest_label = ""
	_refresh_undo_button()


func _unbind_undo_stack() -> void:
	if _undo_stack == null:
		return
	if _undo_stack.stack_changed.is_connected(_on_undo_stack_changed):
		_undo_stack.stack_changed.disconnect(_on_undo_stack_changed)
	if _undo_stack.undo_executed.is_connected(_on_undo_executed):
		_undo_stack.undo_executed.disconnect(_on_undo_executed)
	_undo_stack = null


func _on_undo_stack_changed(count: int, latest_label: String) -> void:
	_undo_count = count
	_undo_latest_label = latest_label
	_toolbar_layout_dirty = true
	_refresh_undo_button()


func _on_undo_executed(label: String) -> void:
	if _report_active:
		return
	_hint_text = "已撤销：%s" % label if label != "" else "已撤销上一步"
	if _status_label != null:
		_status_label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
	_refresh_status()


func _refresh_undo_button() -> void:
	var is_day: bool = (_phase == GameCycle.Phase.DAY)
	if _toolbar_row != null:
		_toolbar_row.visible = is_day
	if drawer != null:
		drawer.visible = is_day
	if _undo_button == null:
		return
	_undo_button.visible = is_day
	var enabled: bool = is_day and _undo_count > 0
	_undo_button.disabled = not enabled
	if _undo_count > 0:
		_undo_button.text = "撤销 (%d)" % _undo_count
		var op_name: String = _undo_latest_label if _undo_latest_label != "" else "建造操作"
		_undo_button.tooltip_text = "撤销上一步：%s (Ctrl+Z)" % op_name
	else:
		_undo_button.text = "撤销"
		_undo_button.tooltip_text = "暂无可撤销的白昼建造/拆除操作 (Ctrl+Z)"
	_apply_compact_style(_undo_button, enabled, Color(0.22, 0.34, 0.50, 1.0), _toolbar_margin_x)
	_undo_button.add_theme_color_override(
		"font_color",
		UkiyoThemePack.PAPER_TEXT if enabled else UkiyoThemePack.WARN_CLAY
	)


func get_undo_button() -> Button:
	return _undo_button


func get_undo_button_text() -> String:
	return _undo_button.text if _undo_button != null else ""


func is_undo_button_enabled() -> bool:
	return _undo_button != null and _undo_button.visible and not _undo_button.disabled


func _on_hull_changed(hull: int, hull_max: int) -> void:
	_hull = hull
	_hull_max = hull_max
	if hull_max > 0 and hull <= int(floor(float(hull_max) * 0.25 + 1e-6)):
		_hull_label.text = "船体 %d/%d 重损" % [hull, hull_max]
		_hull_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.32))
	elif hull_max > 0 and hull <= int(floor(float(hull_max) * 0.50 + 1e-6)):
		_hull_label.text = "船体 %d/%d 受损" % [hull, hull_max]
		_hull_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.32))
	else:
		_hull_label.text = "船体 %d/%d" % [hull, hull_max]
		_hull_label.remove_theme_color_override("font_color")
	_refresh_repair_button()


func _on_scrap_changed(current_scrap: int, _delta: int, _reason: StringName) -> void:
	_scrap = current_scrap
	_scrap_label.text = "废料 %d" % current_scrap
	_refresh_repair_button()
	refresh_build_quotes()


func _on_spirit_jade_changed(current_jade: int, _delta: int, _reason: StringName) -> void:
	_spirit_jade = maxi(current_jade, 0)
	if _spirit_jade_label != null:
		_spirit_jade_label.text = "奉纳玉 %d" % _spirit_jade
	if drawer != null and _toolbar_row != null:
		refresh_special_furniture_buttons()


func _on_event_toast(message: String, _event_id: StringName) -> void:
	if voyage_frozen:
		return
	var clean_msg: String = message.strip_edges()
	if clean_msg == "" or _report_active:
		return
	if _event_id == &"" and _weather_warning_label != null:
		_weather_warning_timer = 4.0
		_weather_warning_label.text = clean_msg
		_weather_warning_label.modulate.a = 1.0
		_weather_warning_label.visible = true
		_layout_weather_warning_banner()
	if _phase == GameCycle.Phase.DAY:
		_hint_text = clean_msg
		if _status_label != null:
			_status_label.add_theme_color_override("font_color", Color(0.55, 0.95, 0.65))
		_refresh_status()


## 危机超时爆发：顶部醒目红字通知，说明扣血与瞬灌积水来源，避免新手误以为“莫名涨水”。
func _show_breach_notice(hazard_kind: StringName) -> void:
	if _breach_notice_panel == null:
		return
	if hazard_kind == &"window_threat" or hazard_kind == &"window_breach":
		_breach_notice_message = "破窗超时！船体 -1，大浪涌入 +20%"
	else:
		_breach_notice_message = "破洞超时！船体 -1，舱内积水持续上涨"
	_breach_notice_timer = 4.0
	if _breach_notice_label != null:
		_breach_notice_label.text = _breach_notice_message
	_breach_notice_panel.modulate.a = 1.0
	_breach_notice_panel.visible = true


func _build_breach_notice() -> void:
	if _breach_notice_panel != null:
		return
	_breach_notice_panel = PanelContainer.new()
	_breach_notice_panel.name = "BreachNotice"
	_breach_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breach_notice_panel.z_index = 72
	_breach_notice_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_breach_notice_panel.offset_left = -330.0
	_breach_notice_panel.offset_right = 330.0
	_breach_notice_panel.offset_top = 156.0
	_breach_notice_panel.offset_bottom = 200.0
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.04, 0.04, 0.94)
	sb.border_color = Color(1.0, 0.34, 0.28, 0.98)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	_breach_notice_panel.add_theme_stylebox_override("panel", sb)
	_breach_notice_label = Label.new()
	_breach_notice_label.name = "BreachNoticeLabel"
	_breach_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breach_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_breach_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_breach_notice_label.theme_type_variation = &"HudAlertLabel"
	UkiyoThemePack.apply_dark_label(_breach_notice_label, Color(1.0, 0.56, 0.46, 1.0), true)
	_breach_notice_panel.add_child(_breach_notice_label)
	_breach_notice_panel.visible = false
	add_child(_breach_notice_panel)


func _tick_breach_notice(delta: float) -> void:
	if _breach_notice_panel == null or not _breach_notice_panel.visible:
		return
	_breach_notice_timer = maxf(_breach_notice_timer - delta, 0.0)
	if _breach_notice_timer <= 0.0:
		_breach_notice_panel.visible = false
		_breach_notice_message = ""
	elif _breach_notice_timer < 0.5:
		_breach_notice_panel.modulate.a = _breach_notice_timer / 0.5


func get_breach_notice_text() -> String:
	return _breach_notice_message


func is_breach_notice_visible() -> bool:
	return _breach_notice_panel != null and _breach_notice_panel.visible


func _on_night_report(repairs: int, survived: bool) -> void:
	var life_text: String = "存活" if survived else "沉没"
	if _cycle != null and _cycle.was_night_skipped:
		life_text = "调试跳过"
	_report_text = "本夜修复 %d 处 · %s" % [repairs, life_text]
	_report_active = true
	_status_label.add_theme_color_override("font_color", COLOR_ALIVE if survived else COLOR_SUNK)
	_refresh_status()


func _on_placement_rejected(reason: StringName, _origin: Vector2i, _size: Vector2i) -> void:
	if _phase != GameCycle.Phase.DAY:
		return
	_hint_text = "无法放置：%s" % _reason_text(reason)
	if not _report_active:
		_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_refresh_status()


## 悬停预览三态提示：绿 = 可立即建造，琥珀黄 = 缺废料，红 = 具体拦截原因。
func _on_build_preview_changed(state: int, _cell: Vector2i, reason: StringName, detail: StringName) -> void:
	if _phase != GameCycle.Phase.DAY:
		return
	_sync_quotes_if_changed()
	if _report_active:
		return
	if _current_build_mode == BuildController.BuildMode.MOVE:
		_move_preview_state = state
		if state == BuildController.PreviewState.BAD:
			_hint_text = "无法搬移：%s" % _reason_text(reason, detail)
		elif not _move_hint_text.is_empty():
			_hint_text = _move_hint_text
		else:
			_hint_text = _access_warning_text
		_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
		_refresh_status()
		return
	match state:
		BuildController.PreviewState.OK:
			_hint_text = _access_warning_text
		BuildController.PreviewState.NO_SCRAP:
			_hint_text = _access_warning_text if not _access_warning_text.is_empty() else (_reason_text(reason) if reason == BuildController.REASON_NO_SPIRIT_JADE else "缺废料")
		_:
			_hint_text = "无法放置：%s" % _reason_text(reason, detail)
	_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_refresh_status()


## 建造预览可达性预警：清晰显示封闭/无解布局提示，不阻断建造。
func _on_build_preview_warning_changed(text: String) -> void:
	_access_warning_text = text
	if _phase != GameCycle.Phase.DAY or _report_active:
		return
	if not text.is_empty():
		_hint_text = text
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.76, 0.30))
		_refresh_status()
	elif _hint_text == _access_warning_text or _hint_text.begins_with("警告："):
		_hint_text = ""
		_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
		_refresh_status()


## 拆除被拒时的补充提示（例如“需先拆除相连的高架平台”）。
func _on_placement_rejected_detail(_reason: StringName, _origin: Vector2i, detail: StringName) -> void:
	if _phase != GameCycle.Phase.DAY:
		return
	var detail_text: String = _detail_text(detail)
	if detail_text == "":
		return
	_hint_text = detail_text
	if not _report_active:
		_status_label.add_theme_color_override("font_color", COLOR_NORMAL)
	_refresh_status()


func _on_hazard_count_changed(hazard_kind: StringName, _cell: Vector2i, outcome: StringName = &"") -> void:
	if _phase == GameCycle.Phase.NIGHT:
		_refresh_status()
	if outcome == HazardManager.OUTCOME_BREACHED:
		_show_breach_notice(hazard_kind)


## 状态栏按优先级渲染：战报优先于建造提示；黑夜与结算阶段隐藏白昼建造提示与选中文本。
func _refresh_status() -> void:
	if _status_label == null:
		return
	if _selection_label != null:
		_selection_label.visible = (_phase == GameCycle.Phase.DAY)
	if _phase == GameCycle.Phase.NIGHT:
		_status_label.visible = true
		_status_label.size_flags_stretch_ratio = 1.35
		if _hazard_manager != null:
			var active_count: int = _hazard_manager.get_active_count()
			var profile: Dictionary = _hazard_manager.get_current_pressure_profile()
			var max_concurrent: int = int(profile.get("effective_max_concurrent", _hazard_manager.get_max_active()))
			var rate_mult: float = float(profile.get("rate_multiplier", 1.0))
			_status_label.text = "危机 %d/%d · 压力 %.2fx" % [active_count, max_concurrent, rate_mult]
			_status_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.68))
		else:
			_status_label.text = ""
	elif _phase == GameCycle.Phase.SUMMARY:
		_status_label.size_flags_stretch_ratio = 1.0
		_status_label.text = _report_text if _report_active else ""
		_status_label.visible = true
	else:
		_status_label.size_flags_stretch_ratio = 1.25
		if _report_active:
			_status_label.text = _report_text
		else:
			_status_label.text = _hint_text
		_status_label.visible = true
	_status_label.tooltip_text = _status_label.text
	_status_label.mouse_filter = Control.MOUSE_FILTER_PASS if _status_label.text.begins_with("无法放置") else Control.MOUSE_FILTER_IGNORE
	_refresh_weather_label()


## 切换白昼计时：手动模式（不自动进黑夜）/ 限时模式（45s 倒计时）。
func _on_toggle_day_timer() -> void:
	if _cycle == null:
		return
	_cycle.set_day_timer_enabled(not _cycle.is_day_timer_enabled())
	if _timer_toggle_button != null:
		_timer_toggle_button.text = _day_timer_text()
	_refresh_timer_label()
	_update_main_button_text()


## 顶栏时间文案：手动白昼不再显示「倒计时 XX s」，改为「不限时」；限时模式/夜间/结算照常显示倒计时。
func _refresh_timer_label() -> void:
	if _cycle == null or _timer_label == null:
		return
	if _cycle.phase == GameCycle.Phase.DAY and not _cycle.is_day_timer_enabled():
		_timer_label.text = "不限时"
	else:
		_timer_label.text = "倒计时 %d s" % ceili(_cycle.time_left)


## 当前顶栏时间文案（自检与调试用）。
func get_timer_label_text() -> String:
	return _timer_label.text if _timer_label != null else ""


## 当前白昼计时开关文案（自检与调试用）。
func get_day_timer_toggle_text() -> String:
	return _timer_toggle_button.text if _timer_toggle_button != null else ""


func _day_timer_text() -> String:
	if _cycle == null:
		return "白昼: --"
	if _cycle.is_day_timer_enabled():
		return "白昼: %ds" % int(_cycle.day_duration)
	return "白昼: 手动"


func _update_main_button_text() -> void:
	if _main_button == null or _cycle == null:
		return
	_main_button.visible = _cycle.phase != GameCycle.Phase.NIGHT
	match _cycle.phase:
		GameCycle.Phase.DAY:
			_main_button.text = "进入黑夜"
		GameCycle.Phase.NIGHT:
			_main_button.text = ""
		_:
			_main_button.text = "下一天"
	if _main_button_styles.is_empty():
		_apply_main_cta_style()
	if _cycle.phase != GameCycle.Phase.DAY:
		_main_button_pulse_time = 0.0
		for box: StyleBoxFlat in _main_button_styles:
			box.border_color = MAIN_CTA_BORDER
	refresh_summary_bar()
	_refresh_pause_stamp_layout()


func _build_summary_and_pause_overlays() -> void:
	if _summary_bar == null:
		_summary_bar = PanelContainer.new()
		_summary_bar.name = "DawnSummaryBar"
		_summary_bar.z_index = 84
		_summary_bar.mouse_filter = Control.MOUSE_FILTER_STOP
		_summary_bar.visible = false
		var sb: StyleBoxTexture = UkiyoThemePack.make_cedar_panel_style(32.0, Vector4(12.0, 6.0, 10.0, 6.0))
		_summary_bar.add_theme_stylebox_override("panel", sb)
		add_child(_summary_bar)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_summary_bar.add_child(hb)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.custom_minimum_size = Vector2(190, 0)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(vb)
		_summary_bar_label = Label.new()
		_summary_bar_label.name = "SummaryCountdownLabel"
		_summary_bar_label.text = "黎明结算 · 0 秒"
		_summary_bar_label.theme_type_variation = &"BodyLabel"
		_summary_bar_label.add_theme_color_override("font_color", Color("ffe3a0"))
		_summary_bar_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(_summary_bar_label)
		_summary_bar_progress = ProgressBar.new()
		_summary_bar_progress.name = "SummaryCountdownBar"
		_summary_bar_progress.custom_minimum_size = Vector2(190, 10)
		_summary_bar_progress.show_percentage = false
		_summary_bar_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(_summary_bar_progress)
		_summary_now_button = _make_button("立即天亮")
		_summary_now_button.name = "SummaryNowButton"
		_summary_now_button.focus_mode = Control.FOCUS_NONE
		_summary_now_button.custom_minimum_size = Vector2(92, 34)
		_summary_now_button.pressed.connect(_on_summary_now_pressed)
		hb.add_child(_summary_now_button)

	if _pause_stamp == null:
		_pause_stamp = PanelContainer.new()
		_pause_stamp.name = "NightPauseStamp"
		_pause_stamp.z_index = 84
		_pause_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pause_stamp.visible = false
		var psb: StyleBoxTexture = UkiyoThemePack.get_cinnabar_button_style("normal", 14.0, 5.0)
		_pause_stamp.add_theme_stylebox_override("panel", psb)
		add_child(_pause_stamp)
		_pause_stamp_label = Label.new()
		_pause_stamp_label.name = "NightPauseStampLabel"
		_pause_stamp_label.text = "已暂停 · 按 [Space] 继续"
		_pause_stamp_label.theme_type_variation = &"SubheadingLabel"
		_pause_stamp_label.add_theme_color_override("font_color", Color("fff4d6"))
		_pause_stamp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pause_stamp.add_child(_pause_stamp_label)


func set_summary_voyage_running(running: bool) -> void:
	_summary_voyage_running = running
	refresh_summary_bar()


func is_summary_bar_visible() -> bool:
	return _summary_bar != null and _summary_bar.visible


func get_summary_bar() -> PanelContainer:
	return _summary_bar


func get_summary_countdown_text() -> String:
	return _summary_bar_label.text if _summary_bar_label != null else ""


func get_summary_now_button() -> Button:
	return _summary_now_button


func refresh_summary_bar() -> void:
	if _summary_bar == null:
		return
	var show_bar: bool = _cycle != null and _cycle.phase == GameCycle.Phase.SUMMARY \
		and _summary_voyage_running and not voyage_frozen
	if show_bar and ((_event_modal != null and _event_modal.is_modal_visible()) or is_gameplay_guide_open()):
		show_bar = false
	_summary_bar.visible = show_bar
	if not show_bar or _cycle == null:
		return
	_summary_bar_label.text = "黎明结算 · %d 秒" % maxi(0, ceili(_cycle.time_left))
	var dur: float = maxf(_cycle.get_phase_duration(), 0.01)
	_summary_bar_progress.max_value = dur
	_summary_bar_progress.value = clampf(_cycle.time_left, 0.0, dur)
	_summary_now_button.disabled = _summary_advancing
	_summary_bar.reset_size()
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280, 720)
	var w: float = _summary_bar.get_combined_minimum_size().x
	var h: float = _summary_bar.get_combined_minimum_size().y
	var x: float = clampf((vp_size.x - w) * 0.5, 4.0, maxf(4.0, vp_size.x - w - 4.0))
	var y: float = maxf(vp_size.y - h - 96.0, get_total_height() + 236.0)
	_summary_bar.position = Vector2(x, y)
	_summary_bar.size = Vector2(w, h)


func _on_summary_now_pressed() -> void:
	if _summary_advancing or _cycle == null or _cycle.phase != GameCycle.Phase.SUMMARY or voyage_frozen:
		return
	if is_crew_dispatch_open():
		close_crew_dispatch()
		return
	if (_event_modal != null and _event_modal.is_modal_visible()) or is_gameplay_guide_open():
		return
	_summary_advancing = true
	_summary_now_button.disabled = true
	_on_force_phase()
	_summary_advancing = false
	refresh_summary_bar()


func set_night_pause_stamp(paused: bool) -> void:
	_night_pause_stamp_on = paused
	_refresh_pause_stamp_layout()


func is_night_pause_stamp_visible() -> bool:
	return _pause_stamp != null and _pause_stamp.visible


func get_night_pause_stamp_text() -> String:
	return _pause_stamp_label.text if _pause_stamp_label != null else ""


func get_night_pause_stamp() -> PanelContainer:
	return _pause_stamp


func _refresh_pause_stamp_layout() -> void:
	if _pause_stamp == null:
		return
	var show_stamp: bool = _night_pause_stamp_on and _cycle != null \
		and _cycle.phase == GameCycle.Phase.NIGHT and not voyage_frozen
	_pause_stamp.visible = show_stamp
	if not show_stamp:
		return
	_pause_stamp.reset_size()
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0:
		vp_size = Vector2(1280, 720)
	var w: float = _pause_stamp.get_combined_minimum_size().x
	var x: float = clampf((vp_size.x - w) * 0.5, 4.0, maxf(4.0, vp_size.x - w - 4.0))
	var y: float = get_total_height() + 6.0
	_pause_stamp.position = Vector2(x, y)
	_pause_stamp.size = Vector2(w, _pause_stamp.get_combined_minimum_size().y)
	if _command_bar != null and _command_bar.visible and _pause_stamp.get_global_rect().intersects(_command_bar.get_global_rect()):
		_pause_stamp.position.y = _command_bar.get_global_rect().end.y + 4.0


func _on_force_phase() -> void:
	if _cycle == null or _cycle.phase == GameCycle.Phase.NIGHT:
		return
	# 派遣条自身是合法模态：第一次点主按钮只收起派遣条，不穿透入夜；其他模态阻塞时同样不穿透。
	if is_crew_dispatch_open():
		close_crew_dispatch()
		return
	if (_event_modal != null and _event_modal.is_modal_visible()) or is_gameplay_guide_open():
		return
	_cycle.force_next_phase()


func _phase_text(phase: int) -> String:
	match phase:
		GameCycle.Phase.NIGHT:
			return "黑夜"
		GameCycle.Phase.SUMMARY:
			return "结算"
		_:
			return "白昼"


## 补充提示码对应的文案（没有补充信息时返回空串）。
func _detail_text(detail: StringName) -> String:
	match detail:
		M2DeckOps.DETAIL_PLATFORM_CHAIN:
			return "需先拆除相连的高架平台"
	return ""


func _reason_text(reason: StringName, detail: StringName = &"") -> String:
	# 家具与竖梯/高架平台的重叠拒绝：统一给出明确中文提示（优先于通用占位原因表）。
	if reason == M2DeckOps.ERR_NO_LADDER_OVERLAP:
		return "该家具不可与竖梯重叠"
	if reason == M2DeckOps.ERR_NO_PLATFORM_OVERLAP:
		return "该家具不可与高架平台重叠"
	if reason == &"wrong_zone":
		var selected: BlockDefinition = BlockCatalog.get_definition(_catalog, _current_selected_block)
		if selected != null:
			return FurnitureSpace.wrong_zone_text(selected)
		return "该设施仅限指定区域"
	if FurnitureSpace.MESSAGES.has(reason):
		return FurnitureSpace.MESSAGES[reason]
	var detail_text: String = _detail_text(detail)
	if detail_text != "":
		return detail_text
	match reason:
		GridModel.REASON_OUT_OF_BOUNDS:
			return "越界"
		GridModel.REASON_OCCUPIED:
			return "已被占用"
		GridModel.REASON_BLOCKED_CELL:
			return "该格不可放置（虚空 / 舷窗 / 平台）"
		GridModel.REASON_INVALID_SIZE:
			return "尺寸非法"
		M2DeckOps.ERR_NO_SUPPORT:
			return "缺少支撑"
		M2DeckOps.ERR_NOT_ADJACENT:
			return "不与已有甲板相邻"
		M2DeckOps.ERR_WRONG_ROW:
			return "该结构需建在对应楼层或甲板位"
		M2DeckOps.ERR_NO_LADDER_OVERLAP:
			return "该家具不可与竖梯重叠"
		M2DeckOps.ERR_NO_PLATFORM_OVERLAP:
			return "该家具不可与高架平台重叠"
		M2DeckOps.ERR_CORE_PLATFORM:
			return "核心破板不可拆"
		M2DeckOps.ERR_CREW_CAPACITY:
			return "拆除后船员编制不足（在船人数超出剩余编制）"
		M2DeckOps.ERR_NOT_OUTERMOST:
			return "只能拆最外侧甲板"
		M2DeckOps.ERR_LOAD_BEARING:
			return "这一段正在承重"
		M2DeckOps.ERR_DISCONNECT:
			return "需先拆除上方悬挑部分"
		M2DeckOps.ERR_NO_TARGET:
			return "无可拆除目标"
		M2DeckOps.ERR_BREAKER_BOX:
			return "关键设施保护：当前不可拆除"
		M2DeckOps.ERR_KEY_FACILITY_PROTECTED:
			return "关键设施保护：当前不可拆除"
		M2DeckOps.ERR_NOT_INTERIOR:
			return "只能建在已建成舱室内"
		M2DeckOps.ERR_OUTER_BOUNDARY:
			return "不能建在船体最外侧边界上"
		M2DeckOps.ERR_LADDER_WELL:
			return "不能建在梯井列上"
		M2DeckOps.ERR_CANTILEVER_LIMIT:
			return "挑台仅限紧贴船舱外墙悬挑 1 格"
		M2DeckOps.ERR_CANTILEVER_CHAIN:
			return "请从外侧向内侧拆除挑台"
		M2DeckOps.ERR_CANTILEVER_DEPENDENCY:
			return "请先拆除受此舱室支撑的外挑台"
		M2DeckOps.ERR_CANTILEVER_ABOVE_CABIN:
			return "下方已有船舱，此处已是屋顶露台"
		M2DeckOps.ERR_CANTILEVER_NO_ANCHOR:
			return "上下均无承托舱壁，无法建造外挑台"
		M2DeckOps.ERR_CANTILEVER_BLOCKED_BY_EDGE_FACILITY:
			return "请先移走内侧露台的打捞起吊机"
		M2DeckOps.ERR_CANTILEVER_SUPPORT:
			return "外部挑台必须紧贴船体外缘"
		BuildController.REASON_ACTOR_STANDING:
			return "角色正站在此处"
		BuildController.REASON_COMPARTMENT_HAS_PUMP:
			return "该分舱已安装抽水泵"
		BuildController.REASON_NO_SCRAP:
			return "废料不足"
		BuildController.REASON_NO_SPIRIT_JADE:
			return "奉纳玉不足"
		BuildController.REASON_MAX_PER_SHIP:
			return "已达全船建造上限"
		BuildController.REASON_FLAG_LOCKED:
			return "尚未解锁该限定家具"
		BuildController.MOVE_REASON_NO_TARGET:
			return "此处没有可搬移的设施"
		BuildController.MOVE_REASON_UNREACHABLE:
			return "目标位置旁没有可达的合闸交互站位"
		BuildController.MOVE_REASON_REF_GONE:
			return "搬移目标已不存在"
		BuildController.MOVE_REASON_NO_SAFE_CELL:
			return "落点没有安全站位，无法搬移"
		_:
			return "当前操作受船体结构限制"


# —— M2 Step 2 水电警示横幅 ——

## 顶栏下方的醒目警示条：只在跳闸或过载保护缓冲期间显示。
func _build_alert_banner() -> void:
	_alert_label = Label.new()
	_alert_label.name = "AlertBanner"
	_alert_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_alert_label.offset_top = get_total_height()
	_alert_label.offset_bottom = get_total_height() + ALERT_HEIGHT
	_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_alert_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_label.theme_type_variation = &"HudAlertLabel"
	_alert_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_alert_label.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.92))
	_alert_label.add_theme_constant_override("outline_size", 2)
	_alert_label.visible = false
	add_child(_alert_label)

	_alert_icon = TextureRect.new()
	_alert_icon.name = "AlertIcon"
	_alert_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_alert_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_alert_icon.position = Vector2(6.0, 2.0)
	_alert_icon.size = Vector2(16.0, 16.0)
	_alert_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_icon.visible = false
	_alert_label.add_child(_alert_icon)
	for key: String in ["hud_icon_power", "hud_icon_water"]:
		var tex: Texture2D = _get_hud_icon(key)
		if tex != null:
			_hud_icons[key] = tex

	_weather_warning_label = Label.new()
	_weather_warning_label.name = "WeatherWarningBanner"
	_weather_warning_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_weather_warning_label.offset_top = get_total_height()
	_weather_warning_label.offset_bottom = get_total_height() + ALERT_HEIGHT
	_weather_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weather_warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_weather_warning_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_warning_label.theme_type_variation = &"HudAlertLabel"
	_weather_warning_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90))
	_weather_warning_label.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.94))
	_weather_warning_label.add_theme_constant_override("outline_size", 2)
	var warn_sb: StyleBox = _make_paper_panel_style(
		Color(0.68, 0.22, 0.06, 0.95),
		HUD_PAPER_MARGIN_PX,
		6.0,
		Vector4(12.0, 1.0, 12.0, 1.0)
	)
	_weather_warning_label.add_theme_stylebox_override("normal", warn_sb)
	_weather_warning_label.visible = false
	add_child(_weather_warning_label)
	_build_space_warning_ui()


## 黎明水电结算与同伴协作贡献展示（N2 + Step 3c）：
## 保留原有水电结算文案 100% 兼容，当夜存在同伴贡献时在附加行清晰展示同伴战报。
func set_dawn_flood_summary(
	flood_damaged: bool,
	residual_max_level: float,
	power_tripped: bool,
	power_restored: bool = false,
	crew_contribution_summary: String = "",
	repair_scrap: int = 0,
	repair_cap: int = -1,
	drain_ratio: float = FloodSystem.FLOOD_CONFIG.dawn_drain_ratio,
	damage_actual: int = -1,
	dawn_drained_vol: float = -1.0
) -> void:
	# damage_actual < 0（旧调用方）按旧语义推导；0 表示触发但已免损；>0 为实际扣血。
	var actual_damage: int = damage_actual
	if actual_damage < 0:
		actual_damage = 1 if flood_damaged else 0
	_dawn_flood_damaged = flood_damaged and actual_damage > 0
	var pct: int = roundi(residual_max_level)
	var power_text: String = "仍处跳闸停电"
	if not power_tripped:
		power_text = "供电已随黎明恢复" if power_restored else "供电正常"
	var drained := roundi(drain_ratio * 100)
	var base_flood_text: String = ""
	if flood_damaged and actual_damage <= 0:
		base_flood_text = "黎明水电结算：高水位 >=80%% 触发泡水，但本次伤害已完全减免（免损，实扣 0 船体耐久）· 已排去 %d%% 积水，残余最高 %d%%（%s）" % [drained, pct, power_text]
	elif flood_damaged:
		base_flood_text = "黎明水电结算：高水位 >=80%% 触发泡水扣 %d 船体耐久！已排去 %d%% 积水，残余最高 %d%%（%s）" % [actual_damage, drained, pct, power_text]
	else:
		base_flood_text = "黎明水电结算：未达 80%% 泡水红线（安全）· 已自动排去 %d%% 积水，残余最高 %d%%（%s）" % [drained, pct, power_text]
	if dawn_drained_vol >= 0.0:
		base_flood_text += " · 实排 %.1f 格" % dawn_drained_vol

	if repair_cap >= 0:
		base_flood_text += "\n抢修废料 %d/%d" % [repair_scrap, repair_cap]
	if _cycle != null and _cycle.was_night_skipped:
		base_flood_text += " · 调试跳过黑夜（无过夜与灾害奖励）"

	var resolved_crew_text: String = crew_contribution_summary.strip_edges()
	if resolved_crew_text == "" and _crew_system != null:
		resolved_crew_text = _crew_system.build_dawn_contribution_summary().strip_edges()
	_dawn_crew_summary_text = resolved_crew_text
	if _dawn_crew_summary_text != "":
		_dawn_summary_text = "%s\n%s" % [base_flood_text, _dawn_crew_summary_text]
	else:
		_dawn_summary_text = base_flood_text

	_dawn_summary_active = true
	if _report_active and _report_text != "":
		var short_flood: String = "余水%d%%" % pct
		if actual_damage > 0:
			short_flood = "泡水-%d耐久" % actual_damage
		elif flood_damaged:
			short_flood = "泡水免损"
		if not _report_text.contains("泡水") and not _report_text.contains("余水"):
			_report_text = "%s · %s" % [_report_text, short_flood]
		_refresh_status()
	_refresh_alert()


func get_dawn_summary_text() -> String:
	return _dawn_summary_text


func get_dawn_crew_summary_text() -> String:
	return _dawn_crew_summary_text


func _refresh_alert() -> void:
	if _alert_label == null:
		return
	var banner_col: Color = COLOR_ALERT_BG
	var icon_key: String = ""
	_alert_label.offset_bottom = get_total_height() + ALERT_HEIGHT
	if _phase == GameCycle.Phase.SUMMARY and (_dawn_summary_active or _dawn_recruit_notice_text != "" or _dawn_jade_reward_text != "" or _dawn_salvage_text != ""):
		var banner_lines: PackedStringArray = PackedStringArray()
		if _dawn_summary_active and _dawn_summary_text != "":
			banner_lines.append(_dawn_summary_text)
		if _dawn_salvage_text != "":
			banner_lines.append(_dawn_salvage_text)
		if _dawn_recruit_notice_text != "":
			banner_lines.append(_dawn_recruit_notice_text)
		if _dawn_jade_reward_text != "":
			banner_lines.append(_dawn_jade_reward_text)
		else:
			banner_lines.append("高潮夜 · 未获奉纳玉" if peak_night else "普通夜 · 无奉纳玉奖励")
		_dawn_details = "\n".join(banner_lines)
		# 结算条只留水电、抢修和同伴明细，奖励与个人战绩集中在战报卡。
		_alert_label.text = "\n".join(banner_lines.slice(0, -1)) if banner_lines.size() > 1 else _dawn_details
		var line_count: int = maxi(_alert_label.text.count("\n") + 1, 1)
		_alert_label.offset_bottom = get_total_height() + ALERT_HEIGHT * float(line_count)
		banner_col = COLOR_ALERT_DAWN_DAMAGE_BG if _dawn_flood_damaged else COLOR_ALERT_DAWN_SAFE_BG
		icon_key = "hud_icon_water"
	elif _alert_tripped:
		_alert_label.text = ALERT_TRIPPED_TEXT
		banner_col = COLOR_ALERT_BG
		icon_key = "hud_icon_power"
	elif _alert_buffer_seconds > 0.0:
		_alert_label.text = ALERT_BUFFER_TEXT % _alert_buffer_seconds
		if has_overloaded_loads():
			_alert_label.text += " · 电力不足，请加建配电箱或蓄电柜"
		banner_col = COLOR_ALERT_BUFFER_URGENT_BG if _alert_buffer_seconds <= 5.0 else COLOR_ALERT_BUFFER_BG
		icon_key = "hud_icon_water"
	elif has_overloaded_loads():
		_alert_label.text = "电力不足，请加建配电箱或蓄电柜"
		banner_col = COLOR_ALERT_BUFFER_URGENT_BG
		icon_key = "hud_icon_power"
	else:
		_alert_label.text = ""
		_alert_label.visible = false
		if _alert_icon != null:
			_alert_icon.visible = false
		_layout_weather_warning_banner()
		return
	var margin_y: float = HUD_PAPER_MARGIN_PX if (_alert_label.offset_bottom - _alert_label.offset_top) >= 40.0 else 6.0
	var box: StyleBox = _make_paper_panel_style(banner_col, HUD_PAPER_MARGIN_PX, margin_y, Vector4(24.0, 1.0, 6.0, 1.0))
	_alert_label.add_theme_stylebox_override("normal", box)
	if _alert_icon != null:
		var icon_tex: Texture2D = _get_hud_icon(icon_key) if icon_key != "" else null
		_alert_icon.texture = icon_tex
		_alert_icon.visible = icon_tex != null
	_alert_label.visible = true
	_layout_weather_warning_banner()


func bind_flood_system(flood: FloodSystem) -> void:
	_flood = flood
	_refresh_alert()


## 是否存在处于「超载」状态的耗电负载（只读查询）。
func has_overloaded_loads() -> bool:
	if _flood == null:
		return false
	for cell: Vector2i in _flood.get_load_cells():
		if _flood.power_status(cell) == "超载":
			return true
	return false


func _sync_power_alert(_level: float, tripped: bool) -> void:
	if _alert_tripped != tripped:
		_alert_tripped = tripped
	_refresh_alert()


func _on_breaker_tripped() -> void:
	_alert_tripped = true
	_refresh_alert()


func _on_breaker_reset() -> void:
	_alert_tripped = false
	_refresh_alert()


func _on_overload_buffer_updated(seconds_left: float) -> void:
	_alert_buffer_seconds = seconds_left
	_refresh_alert()


## 当前警示横幅文本（自检与调试用）。
func get_alert_text() -> String:
	if _alert_label == null:
		return ""
	return _dawn_details if _phase == GameCycle.Phase.SUMMARY and _dawn_details != "" else _alert_label.text


## 警示横幅当前是否显示（自检与调试用）。
func is_alert_visible() -> bool:
	return _alert_label != null and _alert_label.visible


# —— M2 Step 3a 视角模式胶囊 ——

func _build_camera_capsule() -> void:
	_camera_capsule_button = Button.new()
	_camera_capsule_button.name = "CameraModeCapsule"
	_camera_capsule_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_camera_capsule_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_camera_capsule_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_camera_capsule_button.offset_right = -8.0
	_camera_capsule_button.offset_bottom = -46.0
	_camera_capsule_button.offset_top = -74.0
	_camera_capsule_button.custom_minimum_size = Vector2(0.0, 28.0)
	_camera_capsule_button.focus_mode = Control.FOCUS_NONE
	_camera_capsule_button.tooltip_text = "点击或按 Tab 切换视角（总览 / 跟随灵梦）· 滚轮光标缩放 · 右键/中键拖拽 · Home 复位"
	_camera_capsule_button.theme_type_variation = &"HudCameraCapsuleButton"
	UkiyoThemePack.apply_wood_button(_camera_capsule_button, 12.0, 2.0)
	UkiyoThemePack.attach_keycap(_camera_capsule_button, "Tab", "left", 6.0)
	_camera_capsule_button.pressed.connect(func() -> void: EventBus.camera_mode_toggle_requested.emit())
	add_child(_camera_capsule_button)
	_refresh_camera_capsule()


func _apply_capsule_style(button: Button) -> void:
	var states: Dictionary = {
		"normal": Color(0.08, 0.11, 0.16, 0.88),
		"hover": Color(0.14, 0.19, 0.28, 0.94),
		"pressed": Color(0.06, 0.08, 0.12, 0.96),
		"focus": Color(0.08, 0.11, 0.16, 0.88),
	}
	for state: String in states:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = states[state]
		box.border_color = Color(0.42, 0.56, 0.74, 0.78)
		box.set_border_width_all(1)
		box.set_corner_radius_all(10)
		box.content_margin_left = 8.0
		box.content_margin_right = 8.0
		box.content_margin_top = 2.0
		box.content_margin_bottom = 2.0
		button.add_theme_stylebox_override(state, box)


func _on_camera_mode_changed(mode_name: StringName) -> void:
	_camera_mode_name = mode_name
	_refresh_camera_capsule()


func _on_camera_zoom_changed(zoom_value: float) -> void:
	_camera_zoom = zoom_value
	_refresh_camera_capsule()


func _refresh_camera_capsule() -> void:
	if _camera_capsule_button == null:
		return
	var mode_label: String = "跟随" if _camera_mode_name == CameraRig.MODE_FOLLOW else "总览"
	var pct: int = roundi(_camera_zoom * 100.0)
	_camera_capsule_button.text = "视角：%s · %d%%" % [mode_label, pct]


func get_camera_capsule_text() -> String:
	if _camera_capsule_button == null:
		return ""
	return _camera_capsule_button.text


func get_camera_capsule_button() -> Button:
	return _camera_capsule_button


func get_camera_capsule_rect() -> Rect2:
	if _camera_capsule_button == null:
		return Rect2()
	return _camera_capsule_button.get_global_rect()


# —— M2 Step 3b 船员协同指令胶囊与入队提示 ——

func _build_crew_strip() -> void:
	if _crew_strip != null:
		return
	_crew_strip = HudCrewStrip.new()
	add_child(_crew_strip)
	_crew_strip.setup(_art_lib)


func bind_crew_system(crew: CrewSystem) -> void:
	_crew_system = crew
	if _crew_system != null:
		_crew_stance_name = _crew_system.get_stance_name()
	_refresh_crew_stance_capsule()
	refresh_special_furniture_buttons()
	if _crew_strip != null:
		_crew_strip.bind_crew_system(crew)
	if _event_modal != null and _crew_system != null:
		_event_modal.synergies = _crew_system.synergies
		_event_modal.bind_crew_registry(_crew_system.get_registry())


func bind_crew_strip_view(view: Node) -> void:
	if _crew_strip != null:
		_crew_strip.bind_grid_view(view)
	if _event_modal != null:
		_event_modal.bind_grid_view(view)


func _build_event_modal() -> void:
	if _event_modal != null:
		return
	_event_modal = EventModal.new()
	add_child(_event_modal)
	_event_modal.setup(_art_lib)
	if _event_system != null:
		_event_modal.bind_event_system(_event_system)
	if _crew_system != null:
		_event_modal.synergies = _crew_system.synergies
		_event_modal.bind_crew_registry(_crew_system.get_registry())


func bind_event_system(event_system: EventSystem) -> void:
	_event_system = event_system
	if _event_modal != null:
		_event_modal.bind_event_system(event_system)
	refresh_special_furniture_buttons()


func bind_grid(grid: GridModel) -> void:
	_grid = grid
	refresh_special_furniture_buttons()


## 设施 ID -> 中文显示名（供队员栏/悬停卡复用，不暴露内部 catalog）。
func get_block_display_name(block_id: String) -> String:
	var clean: String = block_id.strip_edges()
	if clean == "":
		return ""
	var definition: BlockDefinition = BlockCatalog.get_definition(_catalog, StringName(clean))
	if definition != null and definition.display_name != "":
		return definition.display_name
	return clean


func _build_day_actions() -> void:
	if _day_actions != null:
		return
	_day_actions = HudDayActions.new()
	add_child(_day_actions)
	_day_actions.dispatch_requested.connect(_on_day_actions_dispatch_requested)
	_day_actions.reception_requested.connect(func() -> void: visitor_reception_requested.emit())
	_day_actions.dockside_requested.connect(func() -> void: dockside_recruit_requested.emit())


func get_day_actions() -> HudDayActions:
	return _day_actions


func set_day_visitor_reception_available(available: bool) -> void:
	if _day_actions != null:
		_day_actions.set_visitor_reception_available(available)


func set_dockside_state(
	candidate_count: int,
	has_free_slot: bool = true,
	recruited_today: bool = false,
	cols_to_next_slot: int = 0,
	at_max_slots: bool = false
) -> void:
	if _day_actions != null:
		_day_actions.set_dockside_state(candidate_count, has_free_slot, recruited_today, cols_to_next_slot, at_max_slots)


func refresh_day_actions(
	ap_remaining: int,
	ap_max: int,
	prayed_today: bool,
	modal_open: bool = false,
	dispatch_available: bool = true,
	route_available: bool = false,
	route_locked: bool = false,
	route_tooltip: String = ""
) -> void:
	if _day_actions != null:
		var dispatch_open: bool = is_crew_dispatch_open()
		var has_companions: bool = _crew_system != null and _crew_system.get_companion_count() > 0
		var dispatch_available_now: bool = dispatch_available and has_companions
		var dispatch_remaining: int = _dispatch.get_remaining_slots() if _dispatch != null else 0
		var dispatch_limit: int = _dispatch.get_slot_limit() if _dispatch != null else 1
		var narrow: bool = true
		if is_inside_tree() and get_viewport() != null:
			narrow = get_viewport().get_visible_rect().size.x < 1000.0
		_day_actions.refresh_state(
			ap_remaining, ap_max, prayed_today, _live_phase(), modal_open or dispatch_open,
			dispatch_available_now, dispatch_remaining, dispatch_limit, narrow,
			route_available, route_locked, route_tooltip
		)
		if dispatch_open:
			_day_actions.visible = false


# —— 第 20 棒：白昼船员派遣条（入口按钮 → 底部横向派遣条） ——

func _build_crew_dispatch() -> void:
	if _crew_dispatch != null:
		return
	_crew_dispatch = HudCrewDispatch.new()
	add_child(_crew_dispatch)
	_crew_dispatch.setup(_art_lib)
	_crew_dispatch.panel_opened.connect(_on_crew_dispatch_panel_opened)
	_crew_dispatch.panel_closed.connect(_on_crew_dispatch_panel_closed)
	_crew_dispatch.dispatch_requested.connect(_on_crew_dispatch_requested)


func bind_dispatch_system(dispatch: CrewDispatchSystem) -> void:
	_dispatch = dispatch
	if _crew_dispatch != null:
		_crew_dispatch.bind_systems(dispatch, _crew_system)
	if _crew_strip != null:
		_crew_strip.bind_dispatch_system(dispatch)
	refresh_crew_dispatch()


func get_crew_dispatch_panel() -> HudCrewDispatch:
	return _crew_dispatch


func is_crew_dispatch_open() -> bool:
	return _crew_dispatch != null and _crew_dispatch.is_open()


func is_dispatch_open() -> bool:
	return is_crew_dispatch_open()


func _sync_dispatch_whitebox() -> void:
	if _crew_dispatch == null or _crew_strip == null:
		return
	if _crew_strip.has_method("is_whitebox_mode"):
		_crew_dispatch.set_whitebox_mode(bool(_crew_strip.call("is_whitebox_mode")))


func _on_day_actions_dispatch_requested() -> void:
	open_crew_dispatch()


func _on_crew_dispatch_requested(crew_id: StringName, station_id: StringName) -> void:
	crew_dispatch_requested.emit(crew_id, station_id)


func _on_crew_dispatch_panel_opened() -> void:
	_hide_conflicts_for_crew_dispatch()
	crew_dispatch_toggled.emit(true)


func _on_crew_dispatch_panel_closed() -> void:
	_restore_conflicts_after_crew_dispatch()
	crew_dispatch_toggled.emit(false)


func _hide_conflicts_for_crew_dispatch() -> void:
	if not _dispatch_restore_visibility.is_empty():
		return
	if _crew_strip != null:
		_crew_strip.set_dispatch_suppressed(true)
	if _day_actions != null:
		_dispatch_restore_visibility["day_actions"] = _day_actions.visible
		_day_actions.visible = false
	if _camera_capsule_button != null:
		_dispatch_restore_visibility["camera_capsule"] = _camera_capsule_button.visible
		_camera_capsule_button.visible = false


func _restore_conflicts_after_crew_dispatch() -> void:
	if _crew_strip != null:
		_crew_strip.set_dispatch_suppressed(false)
	if _day_actions != null:
		_day_actions.visible = bool(_dispatch_restore_visibility.get("day_actions", _live_phase() == GameCycle.Phase.DAY))
	if _camera_capsule_button != null:
		_camera_capsule_button.visible = bool(_dispatch_restore_visibility.get("camera_capsule", true))
	_dispatch_restore_visibility.erase("day_actions")
	_dispatch_restore_visibility.erase("camera_capsule")


## 由右下行动面板入口或自检直接调用：打开底部派遣条。
func open_crew_dispatch() -> bool:
	if _crew_dispatch == null or _crew_system == null or _dispatch == null:
		return false
	if _live_phase() != GameCycle.Phase.DAY:
		return false
	if _event_modal != null and _event_modal.is_modal_visible():
		return false
	if is_gameplay_guide_open():
		close_gameplay_guide()
	if is_crew_dispatch_open():
		_sync_dispatch_whitebox()
		_crew_dispatch.refresh()
		return true
	_sync_dispatch_whitebox()
	return _crew_dispatch.open_panel()


func close_crew_dispatch() -> void:
	if _crew_dispatch != null and _crew_dispatch.is_open():
		_crew_dispatch.close_panel()


## 刷新派遣条（auto_advance=true 时成功派遣后自动跳到下一位可派同伴）。
func refresh_crew_dispatch(auto_advance: bool = false) -> void:
	if _crew_dispatch != null and _crew_dispatch.has_method("refresh_probe_hint"):
		_crew_dispatch.refresh_probe_hint()
	if _crew_dispatch != null and _crew_dispatch.is_open():
		_sync_dispatch_whitebox()
		_crew_dispatch.refresh(auto_advance)
	if _crew_strip != null:
		_crew_strip.refresh()


func show_crew_dispatch_feedback(message: String, positive: bool = true) -> void:
	if _crew_dispatch != null:
		_crew_dispatch.set_feedback(message, positive)


## 读档后有在船同伴则不再弹首次招募派遣引导。
func mark_dispatch_hint_done(has_companions: bool) -> void:
	if has_companions:
		_dispatch_first_recruit_hint_pending = false
		_dispatch_first_recruit_hint_done = true


func show_day_action_feedback(message: String, positive: bool = true) -> void:
	var clean: String = message.strip_edges()
	clean = _consume_first_recruit_dispatch_hint(clean)
	if clean == "" or _live_phase() != GameCycle.Phase.DAY:
		return
	_hint_text = clean
	if _status_label != null and not _report_active:
		_status_label.add_theme_color_override("font_color", COLOR_ALIVE if positive else Color(0.98, 0.84, 0.45))
	_refresh_status()


## 第 20 棒：首次招募同伴后补一句派遣引导（仅在白昼首次反馈时消费一次）。
func _consume_first_recruit_dispatch_hint(message: String) -> String:
	if not _dispatch_first_recruit_hint_pending:
		return message
	_dispatch_first_recruit_hint_pending = false
	_dispatch_first_recruit_hint_done = true
	var suffix: String = "新同伴可点右下【同伴派遣】派活"
	if message.contains(suffix):
		return message
	if message == "":
		return suffix
	return message + " · " + suffix


func set_dawn_jade_reward(amount: int, bonus: int = 0) -> void:
	_dawn_jade_reward_text = "高潮夜保底 +%d 玉" % amount
	if bonus > 0:
		_dawn_jade_reward_text += " · 无伤额外奖励 +%d 玉" % bonus
	_refresh_alert()


func get_dawn_jade_reward_text() -> String:
	return _dawn_jade_reward_text


func set_dawn_salvage_scrap(amount: int) -> void:
	_dawn_salvage_text = ("挑台打捞收益：+%d 废料" % amount) if amount > 0 else ""
	_refresh_alert()


func get_dawn_salvage_text() -> String:
	return _dawn_salvage_text


func _build_special_furniture_row(furniture_costs: Dictionary) -> void:
	if _toolbar_row == null or not _special_furniture_meta.is_empty() or drawer == null:
		return

	var blocks_data: Dictionary = BlockCatalog.furniture_data()
	var entries: Array = []
	for list_key: String in ["blocks", "milestone_blocks"]:
		var raw_blocks: Variant = blocks_data.get(list_key, [])
		if raw_blocks is Array:
			entries.append_array(raw_blocks as Array)
	var energy_ids: Array[StringName] = []
	var crew_ids: Array[StringName] = []
	for bid_key: Variant in _furniture_quote_specs.keys():
		var normal_id: StringName = bid_key as StringName
		if _furniture_buttons.has(normal_id) and str(_panel_category.get(normal_id, "")) == "energy" and not energy_ids.has(normal_id):
			energy_ids.append(normal_id)
	for entry_var: Variant in entries:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var id_str: String = str(entry.get("id", "")).strip_edges()
		if id_str == "":
			continue
		var bid: StringName = StringName(id_str)
		if _furniture_buttons.has(bid):
			continue
		var build_tab: String = str(entry.get("build_tab", "normal")).strip_edges()
		var jade_cost: int = maxi(int(entry.get("spirit_jade_cost", 0)), 0)
		var req_flag: String = str(entry.get("required_flag", "")).strip_edges()
		if build_tab != "special" and jade_cost <= 0 and req_flag == "":
			continue
		var scrap_cost: int = int(furniture_costs.get(id_str, entry.get("cost", 0)))
		var max_per_ship: int = maxi(int(entry.get("max_per_ship", entry.get("max_count", 0))), 0)
		var def: BlockDefinition = BlockCatalog.get_definition(_catalog, bid)
		if def != null and def.hide_from_build_bar:
			continue
		var full_title: String = def.display_name if def != null else str(entry.get("display_name", id_str))
		var short_name: String = def.short_name if (def != null and def.short_name != "") else str(entry.get("short_name", full_title))
		var art_key: String = def.art_key if (def != null and def.art_key != "") else str(entry.get("art_key", ""))
		var desc_text: String = def.description if (def != null and def.description != "") else str(entry.get("description", str(entry.get("note", full_title))))
		var size_vec: Vector2i = def.size if def != null else BlockCatalog._parse(entry).size
		var quoted_scrap: int = _quote_cost(scrap_cost)
		var power_line: String = ""
		if def != null:
			power_line = def.power_wording()
		elif bool(entry.get("is_power_source", false)):
			power_line = "提供电力 +%d（电源）" % maxi(int(entry.get("power_capacity", 0)), 0)
		elif bool(entry.get("consumes_power", false)):
			power_line = "消耗电力 -%d" % maxi(int(entry.get("power_draw", 1)), 1)
		var meta_seed: Dictionary = {
			"label_style": "general" if entry.get("general", false) else "default",
			"short_name": short_name,
			"size_text": "%d×%d" % [size_vec.x, size_vec.y],
			"full_title": full_title,
			"cap_text": ("限 %d 座" % max_per_ship) if max_per_ship > 0 else "不限",
			"desc_text": desc_text,
			"power_line": power_line,
			"jade_cost": jade_cost,
			"scrap_base": scrap_cost,
		}
		var base_label: String = _special_base_label(meta_seed, quoted_scrap)
		var btn: Button = _make_button(base_label, "", 48)
		btn.name = "SpecialFurniture_%s" % id_str
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.set_meta("ukiyoe_build_card", true)
		var icon_tex: Texture2D = _resolve_block_icon(def, bid, 48)
		if icon_tex != null:
			btn.icon = icon_tex
			btn.expand_icon = true
			btn.set_meta("icon_tex_path", icon_tex.resource_path)
		btn.tooltip_text = _special_details_text(meta_seed, quoted_scrap)
		var base_theme: Theme = ThemeDB.get_project_theme()
		var tt_theme: Theme = base_theme.duplicate() if base_theme != null else Theme.new()
		tt_theme.set_font_size("font_size", "TooltipLabel", 14)
		btn.theme = tt_theme
		btn.pressed.connect(_choose_build_card.bind(bid))
		btn.gui_input.connect(_tier_card_input.bind(bid))
		_furniture_buttons[bid] = btn
		var owner_id: StringName = StringName(BlockCatalog.owner(entry))
		var category: String = "crew" if owner_id != &"" else "energy"
		var group: String = "" if category == "crew" else _classify_energy_group(bid, def, entry)
		if group == ENERGY_GROUP_FORTRESS:
			category = "fortress"
		_panel_category[bid] = category
		_panel_group[bid] = group
		var meta: Dictionary = meta_seed.duplicate(true)
		meta["art_key"] = art_key
		meta["owner"] = owner_id
		meta["required_flag"] = req_flag
		meta["max_per_ship"] = max_per_ship
		meta["base_label"] = base_label
		meta["details"] = btn.tooltip_text
		meta["title"] = full_title
		meta["effect"] = desc_text
		meta["power_line"] = power_line
		meta["quote"] = def.unlock_quote if def != null else ""
		meta["scrap_cost"] = quoted_scrap
		meta["category"] = category
		meta["group"] = group
		_special_furniture_meta[bid] = meta
		if category == "crew":
			crew_ids.append(bid)
		else:
			energy_ids.append(bid)
	_populate_energy_panel(energy_ids)
	_populate_crew_panel(crew_ids)


func _populate_energy_panel(entries: Array[StringName]) -> void:
	if drawer == null:
		return
	var tiers := HullTierSystem.new().get_all_tiers()
	var extras: Array[StringName] = []
	for category: String in ["energy", "fortress"]:
		var container := drawer.energy_cards if category == "energy" else drawer.fortress_cards
		var order := _panel_order_energy if category == "energy" else _panel_order_fortress
		order.clear()
		for tier: Dictionary in tiers:
			var group: Array[StringName] = []
			for bid: StringName in entries:
				if _panel_category[bid] != category:
					continue
				var card: BlockDefinition = _catalog.get(bid)
				if card == null or card.required_hull_tier != int(tier.tier_index):
					continue
				# 未纳入世代的旧图纸继续按原条件展示，不计入世代设施数。
				if not _raw_furniture_entries.get(bid, {}).has("required_hull_tier"):
					extras.append(bid)
				else:
					group.append(bid)
			if group.is_empty():
				continue
			drawer.add_tier_header(container, tier)
			group.sort_custom(_energy_sort_less)
			for bid: StringName in group:
				drawer.add_card_to(container, _furniture_buttons[bid])
				order.append(bid)
	if not extras.is_empty():
		drawer.add_section_header(drawer.energy_cards, "其他图纸")
		for bid: StringName in extras:
			drawer.add_card_to(drawer.energy_cards, _furniture_buttons[bid])


func _tier_card_input(event: InputEvent, bid: StringName) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_show_tier_lock(bid)


func _show_tier_lock(bid: StringName) -> bool:
	var card: BlockDefinition = _catalog.get(bid)
	if _grid == null or _grid.is_tier_unlocked(card):
		return false
	var tier := _grid.hull_tier_system.get_tier_by_index(card.required_hull_tier)
	show_artwork_toast("%s · %s" % [tier.name, SpecialBuildDrawer.tier_requirement(tier)], 2.5)
	return true


func _choose_build_card(bid: StringName) -> void:
	if _show_tier_lock(bid):
		return
	EventBus.block_selection_requested.emit(bid)
	set_build_tab("normal")


func _populate_crew_panel(entries: Array[StringName]) -> void:
	if drawer == null:
		return
	_panel_order_crew.clear()
	var sorted: Array[StringName] = _sorted_crew_ids(entries)
	if _crew_panel_header == null:
		_crew_panel_header = Label.new()
		_crew_panel_header.name = "CrewPanelHeader"
		_crew_panel_header.text = "在船船员的专属设施优先置顶"
		_crew_panel_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UkiyoThemePack.apply_dark_label(_crew_panel_header, UkiyoThemePack.MUTED_SAND, false)
		drawer.crew_cards.add_child(_crew_panel_header)
	for bid: StringName in sorted:
		var btn: Button = _furniture_buttons.get(bid, null) as Button
		if btn == null:
			continue
		drawer.add_card_to(drawer.crew_cards, btn, 88.0)
		_panel_order_crew.append(bid)


func _sorted_crew_ids(ids: Array) -> Array[StringName]:
	var sorted: Array[StringName] = []
	for value: Variant in ids:
		sorted.append(value as StringName)
	sorted.sort_custom(func(a: StringName, b: StringName) -> bool:
		return _crew_sort_less(a, b))
	return sorted


func _crew_sort_less(a: StringName, b: StringName) -> bool:
	var oa: bool = _is_owner_onboard(a)
	var ob: bool = _is_owner_onboard(b)
	if oa != ob:
		return oa
	var ma: Dictionary = _special_furniture_meta.get(a, {}) as Dictionary
	var mb: Dictionary = _special_furniture_meta.get(b, {}) as Dictionary
	var sa: String = "%s|%s" % [str(ma.get("owner", "")), str(a)]
	var sb: String = "%s|%s" % [str(mb.get("owner", "")), str(b)]
	return sa < sb


func _is_owner_onboard(bid: StringName) -> bool:
	if _crew_system == null:
		return false
	var meta: Dictionary = _special_furniture_meta.get(bid, {}) as Dictionary
	var owner: StringName = meta.get("owner", &"") as StringName
	return owner != &"" and _crew_system.is_onboard(owner)


func _reorder_crew_cards() -> void:
	if drawer == null or drawer.crew_cards == null or _panel_order_crew.is_empty():
		return
	var sorted: Array[StringName] = _sorted_crew_ids(_panel_order_crew)
	if _crew_panel_header != null and _crew_panel_header.get_parent() == drawer.crew_cards:
		drawer.crew_cards.move_child(_crew_panel_header, 0)
	var idx: int = 1 if _crew_panel_header != null else 0
	for bid: StringName in sorted:
		var btn: Button = _furniture_buttons.get(bid, null) as Button
		if btn != null and btn.get_parent() == drawer.crew_cards:
			drawer.crew_cards.move_child(btn, idx)
			idx += 1
	_panel_order_crew = sorted


## 复用现有贴图/图标；缺图时回退程序小图标（不新增外部美术资产）。
func _load_ui_icon_override(path: String) -> Texture2D:
	if _ui_icon_overrides.has(path):
		return _ui_icon_overrides[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path, "Texture2D"):
		var res: Resource = load(path)
		if res is Texture2D:
			tex = res as Texture2D
	_ui_icon_overrides[path] = tex
	return tex


func _active_visual_tier_id() -> String:
	if _grid != null and _grid.hull_tier_system != null:
		return _grid.hull_tier_system.get_active_visual_tier_id()
	return ""


func _resolve_block_icon(definition: BlockDefinition, block_id: StringName, _icon_px: int) -> Texture2D:
	if definition != null:
		var tier_path: String = definition.resolve_tier_texture_path(_active_visual_tier_id())
		if not tier_path.is_empty():
			var tier_tex: Texture2D = _load_ui_icon_override(tier_path)
			if tier_tex != null:
				return tier_tex
	# 吸水垫：卡片图例沿用清晰草垫图标；局内甲板贴图仍走 manifest 的 art_manifest 旧图。
	if block_id == &"mat_2x1":
		var mat_icon: Texture2D = _load_ui_icon_override(MAT_2X1_ICON_PATH)
		if mat_icon != null:
			# 保留既有 hud_icon_water 在 _hud_icons 中的原资源注册（Batch3 10 枚 HUD 图标自检口径不变）。
			if not _hud_icons.has("hud_icon_water"):
				var legacy_water_icon: Texture2D = _get_hud_icon("hud_icon_water")
				if legacy_water_icon != null:
					_hud_icons["hud_icon_water"] = legacy_water_icon
			return mat_icon
	# 优先与船内实际摆放贴图保持一致：先查 definition.art_key，再查 GridView.state_art["on"]（修复 pump_1x1 / donation_box_1x1 回退旧图标）。
	if definition != null and definition.art_key != "" and _art_lib != null and _art_lib.has_entry(definition.art_key):
		var art_tex: Texture2D = _art_lib.get_texture(definition.art_key)
		if art_tex != null:
			return art_tex
	if GridView.state_art.has(block_id) and _art_lib != null:
		var states: Dictionary = GridView.state_art.get(block_id, {}) as Dictionary
		var state_on_key: String = str(states.get("on", "")).strip_edges()
		if state_on_key != "" and _art_lib.has_entry(state_on_key):
			var state_tex: Texture2D = _art_lib.get_texture(state_on_key)
			if state_tex != null:
				# 保留 Batch3 10 枚 HUD 图标注册口径（卡片图例仍显示 state_art["on"] 新精灵如 water_pump_on / saisen_box）。
				if block_id == &"pump_1x1" and not _hud_icons.has("hud_icon_pump"):
					var legacy_pump_icon: Texture2D = _get_hud_icon("hud_icon_pump")
					if legacy_pump_icon != null:
						_hud_icons["hud_icon_pump"] = legacy_pump_icon
				return state_tex
	var fallback_key: String = "tool_generic"
	if definition != null and definition.traits.has(FloodSystem.PUMP_TRAIT):
		fallback_key = "hud_icon_pump"
	elif definition != null and definition.is_power_source:
		fallback_key = "hud_icon_power"
	elif definition != null and definition.passable and definition.speed_multiplier < 1.0:
		fallback_key = "hud_icon_water"
	elif definition != null and definition.wall_mounted:
		fallback_key = "hud_icon_partition"
	var fallback_tex: Texture2D = _get_hud_icon(fallback_key)
	if fallback_tex != null and not fallback_key.begins_with("tool_"):
		_hud_icons[fallback_key] = fallback_tex
	return fallback_tex


## 按当前船体展示外观即时刷新建造抽屉内带分世代贴图设施的卡片图标。
func refresh_tier_block_icons() -> void:
	for bid_var: Variant in _furniture_buttons.keys():
		var bid: StringName = bid_var as StringName
		var def: BlockDefinition = BlockCatalog.get_definition(_catalog, bid)
		if def == null or def.tier_texture_paths.is_empty():
			continue
		var btn: Button = _furniture_buttons[bid_var] as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var icon_tex: Texture2D = _resolve_block_icon(def, bid, 48)
		if icon_tex == null:
			continue
		btn.icon = icon_tex
		btn.set_meta("icon_tex_path", icon_tex.resource_path)
		var slot: PanelContainer = btn.get_node_or_null("CardIconSlot") as PanelContainer
		if slot != null:
			var rect: TextureRect = slot.get_node_or_null("CardIconRect") as TextureRect
			if rect != null:
				rect.texture = icon_tex


func toggle_build_drawer() -> void:
	if _active_build_tab == "normal":
		set_build_tab(_last_opened_build_tab)
	else:
		set_build_tab("normal")


func set_build_tab(tab_name: String) -> void:
	var clean: String = "normal"
	if tab_name == "special":
		clean = "special"
	elif tab_name in ["energy", "fortress"]:
		clean = tab_name
	_active_build_tab = clean
	if clean in ["energy", "fortress", "special"]:
		_last_opened_build_tab = clean
	if clean == "special":
		_special_tab_has_new_unlock = false
	elif clean == "energy":
		_energy_tab_has_new_unlock = false
	if drawer != null:
		drawer.set_active_tab(clean)
		drawer.visible = (_phase == GameCycle.Phase.DAY)
	refresh_special_furniture_buttons()


func get_build_tab() -> String:
	return _active_build_tab


func get_last_opened_build_tab() -> String:
	return _last_opened_build_tab


func get_build_menu_toggle_button() -> Button:
	return _build_menu_toggle_btn


func is_build_menu_dot_visible() -> bool:
	return _build_menu_dot != null and _build_menu_dot.visible


func get_build_tab_button(tab_name: String) -> Button:
	if tab_name == "toggle" or tab_name == "main":
		return _build_menu_toggle_btn
	if tab_name == "fortress":
		return _build_tab_fortress_btn
	if tab_name == "special":
		return _build_tab_special_btn
	if tab_name == "energy":
		return _build_tab_energy_btn
	return _build_tab_energy_btn


func get_energy_entry_button() -> Button:
	return _build_tab_energy_btn


func get_crew_entry_button() -> Button:
	return _build_tab_special_btn


func is_energy_tab_dot_visible() -> bool:
	return _energy_tab_dot != null and _energy_tab_dot.visible


## 高亮左侧「能源与家具」入口（新档第 1 天引导找电源/水泵用）。
func set_build_menu_energy_hint(enabled: bool) -> void:
	if _energy_hint_enabled == enabled:
		return
	_energy_hint_enabled = enabled
	_update_build_tab_styles()


func is_special_tab_dot_visible() -> bool:
	return _special_tab_dot != null and _special_tab_dot.visible


func _count_placed_block_on_grid(block_id: StringName) -> int:
	if _grid == null or block_id == &"":
		return 0
	var count: int = 0
	var seen: Dictionary = {}
	var full: Rect2i = _grid.get_full_bounds()
	for y: int in range(full.position.y, full.position.y + full.size.y):
		for x: int in range(full.size.x):
			var cell: Vector2i = Vector2i(full.position.x + x, y)
			for occ: GridModel.Occupant in _grid.get_occupants_at(cell):
				if seen.has(occ.id):
					continue
				seen[occ.id] = true
				if occ.block_type == block_id:
					count += 1
	return count


var _last_energy_tab_count: int = 0
var _last_crew_tab_count: int = 0


func refresh_special_furniture_buttons() -> void:
	if drawer == null:
		return
	drawer.visible = (_phase == GameCycle.Phase.DAY)
	_refresh_quote_labels_only()
	refresh_tier_block_icons()
	_reorder_crew_cards()
	var is_energy_tab: bool = (_active_build_tab == "energy")
	var is_special_tab: bool = (_active_build_tab == "special")
	drawer.refresh_tiers(_grid.hull_tier_system if _grid != null else null)
	if drawer.active_tab != _active_build_tab or drawer.expanded != (_active_build_tab != "normal"):
		drawer.set_active_tab(_active_build_tab)
	# 普通家具（能源与家具面板）：状态字随资源实时刷新；未解锁前隐藏。
	for bid_key: Variant in _furniture_quote_specs.keys():
		var nbid: StringName = bid_key as StringName
		var nbtn: Button = _furniture_buttons.get(nbid, null) as Button
		if nbtn == null or not is_instance_valid(nbtn):
			continue
		var nspec: Dictionary = _furniture_quote_specs[nbid] as Dictionary
		var nreq: String = str(nspec.get("required_flag", "")).strip_edges()
		var nunlocked: bool = (nreq == "") or (_event_system != null and _event_system.has_flag(nreq))
		nbtn.visible = is_energy_tab and nunlocked
		nbtn.disabled = not nunlocked
	var count_crew := 0
	for bid_var: Variant in _special_furniture_meta.keys():
		var bid: StringName = bid_var as StringName
		var btn: Button = _furniture_buttons.get(bid, null) as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var meta: Dictionary = _special_furniture_meta[bid] as Dictionary
		var req_flag: String = str(meta.get("required_flag", "")).strip_edges()
		var unlocked: bool = (req_flag == "") or (_event_system != null and _event_system.has_flag(req_flag))
		var owner: StringName = meta.get("owner", &"") as StringName
		if owner != &"":
			unlocked = unlocked and _crew_system != null and _crew_system.is_onboard(owner)
		var blueprint_available := unlocked
		var card: BlockDefinition = _catalog.get(bid)
		var tier_locked := _grid != null and not _grid.is_tier_unlocked(card)
		unlocked = unlocked and not tier_locked
		btn.modulate = Color("b0aaa4") if tier_locked else Color.WHITE
		btn.add_theme_color_override("font_disabled_color", UkiyoThemePack.PAPER_TEXT if tier_locked else UkiyoThemePack.WARN_CLAY)
		meta["unlocked"] = unlocked
		meta["locked_unlock"] = not unlocked
		var category: String = str(meta.get("category", "energy"))
		if category == "crew":
			if unlocked:
				count_crew += 1
		if unlocked and not _known_blueprints.has(bid):
			_known_blueprints[bid] = true
			if category == "crew" and not is_special_tab:
				_special_tab_has_new_unlock = true
			elif category == "energy" and not is_energy_tab:
				_energy_tab_has_new_unlock = true
		var max_per_ship: int = int(meta.get("max_per_ship", 0))
		var placed: int = _count_placed_block_on_grid(bid)
		var at_cap: bool = (max_per_ship > 0 and placed >= max_per_ship)
		var locked: bool = _grid != null and card != null and _grid.is_exclusive_locked(card)
		btn.disabled = at_cap or locked or not unlocked
		var scrap_cost: int = int(meta.get("scrap_cost", meta.get("scrap_base", 0)))
		var jade_cost: int = int(meta.get("jade_cost", 0))
		var scrap_ok: bool = _economy.can_afford(scrap_cost) if _economy != null else (_scrap >= scrap_cost)
		var jade_ok: bool = _economy.can_spend_spirit_jade(jade_cost) if _economy != null else (_spirit_jade >= jade_cost)
		var affordable: bool = scrap_ok and jade_ok
		drawer.describe(btn, bid, meta, _crew_system, placed, at_cap, locked, affordable)
		if category == "crew":
			btn.visible = is_special_tab and unlocked
		else:
			btn.visible = _active_build_tab == category and blueprint_available
	_last_energy_tab_count = _panel_order_energy.size()
	_last_crew_tab_count = count_crew
	_update_build_tab_styles()


func _update_build_tab_styles() -> void:
	var is_open: bool = (_active_build_tab != "normal")
	var is_energy_tab: bool = (_active_build_tab == "energy")
	var is_special_tab: bool = (_active_build_tab == "special")
	var has_unread: bool = (_energy_tab_has_new_unlock or _special_tab_has_new_unlock)
	if _build_menu_toggle_btn != null:
		var total_count: int = _last_energy_tab_count + _panel_order_fortress.size() + _last_crew_tab_count
		_build_menu_toggle_btn.text = "设施建造 · %d" % total_count if not is_open else "设施建造"
		var main_hint: bool = _energy_hint_enabled and not is_open
		var main_bg: Color = Color(0.55, 0.40, 0.14, 1.0) if main_hint else Color(0.20, 0.38, 0.58, 1.0)
		_apply_compact_style(_build_menu_toggle_btn, is_open or main_hint, main_bg)
		_build_menu_toggle_btn.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT if (is_open or main_hint) else UkiyoThemePack.PAPER_TEXT)
		if _build_menu_dot != null:
			_build_menu_dot.visible = has_unread and not is_open
	if _build_tab_energy_btn != null:
		_build_tab_energy_btn.text = "通用 · %d" % _last_energy_tab_count
		var e_hint: bool = _energy_hint_enabled and not is_energy_tab
		var e_bg: Color = Color(0.55, 0.40, 0.14, 1.0) if e_hint else Color(0.20, 0.38, 0.58, 1.0)
		_apply_compact_style(_build_tab_energy_btn, is_energy_tab or e_hint, e_bg)
		if e_hint:
			_build_tab_energy_btn.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT)
			_build_tab_energy_btn.tooltip_text = "通用设施：基础配电箱、抽水泵、吸水垫与通用机关装饰（新手指引：先来这里找电源与水泵）"
		else:
			_build_tab_energy_btn.add_theme_color_override("font_color", UkiyoThemePack.PAPER_TEXT)
			_build_tab_energy_btn.tooltip_text = "通用设施：基础配电箱、抽水泵、吸水垫与通用机关装饰（数字键 1–6 映射保留）"
		if _energy_tab_dot != null:
			_energy_tab_dot.visible = _energy_tab_has_new_unlock and not is_energy_tab
	if _build_tab_fortress_btn != null:
		_build_tab_fortress_btn.text = "堡垒 · %d" % _panel_order_fortress.size()
		_apply_compact_style(_build_tab_fortress_btn, _active_build_tab == "fortress")
	if _build_tab_special_btn != null:
		_build_tab_special_btn.text = "船员 · %d" % _last_crew_tab_count
		_apply_compact_style(_build_tab_special_btn, is_special_tab, Color(0.55, 0.40, 0.14, 1.0))
		if _special_tab_dot != null:
			_special_tab_dot.visible = _special_tab_has_new_unlock and not is_special_tab
	_layout_build_drawer()


## 面板结构只读查询（自检/调试用）。
func get_energy_panel_entries() -> Array[StringName]:
	return _panel_order_energy.duplicate()


func get_fortress_panel_entries() -> Array[StringName]:
	return _panel_order_fortress.duplicate()


func get_crew_panel_entries() -> Array[StringName]:
	return _panel_order_crew.duplicate()


func get_build_menu_category(block_id: StringName) -> String:
	return str(_panel_category.get(block_id, ""))


func get_build_menu_group(block_id: StringName) -> String:
	return str(_panel_group.get(block_id, ""))


func get_toolbar_buttons() -> Array[Button]:
	var out: Array[Button] = []
	if _toolbar_row == null:
		return out
	for child: Node in _toolbar_row.get_children():
		if child is Button:
			out.append(child as Button)
	return out


func get_energy_cards_container() -> VBoxContainer:
	return drawer.energy_cards if drawer != null else null


func get_crew_cards_container() -> VBoxContainer:
	return drawer.crew_cards if drawer != null else null


func get_special_furniture_button(block_id: StringName) -> Button:
	_sync_quotes_if_changed()
	return _furniture_buttons.get(block_id, null) as Button


func _on_event_state_updated(_event_id: StringName, _option_id: StringName, _card_data: Dictionary) -> void:
	refresh_special_furniture_buttons()


func _on_event_state_updated_closed(_event_id: StringName, _option_id: StringName) -> void:
	refresh_special_furniture_buttons()


func get_event_modal() -> EventModal:
	return _event_modal


## 世界悬停卡的 HUD 侧阻塞源：左侧建造面板展开、账本展开、事件弹窗或玩法图解打开时统一返回 true。
func is_hover_blocking_overlay_open() -> bool:
	if drawer != null and drawer.visible and drawer.expanded:
		return true
	var ledger := get_node_or_null("HudLedger")
	if ledger != null and ledger.has_method("is_expanded") and bool(ledger.call("is_expanded")):
		return true
	if _event_modal != null and _event_modal.is_modal_visible():
		return true
	if is_gameplay_guide_open():
		return true
	if is_crew_dispatch_open():
		return true
	return false


# —— 玩法图解（顶栏常驻「? 图解」一页式速查弹窗） ——

func _ensure_guide_overlay() -> void:
	if _guide_overlay != null and is_instance_valid(_guide_overlay):
		return
	_guide_overlay = GameplayGuideOverlay.new()
	_guide_overlay.name = "GameplayGuideOverlay"
	add_child(_guide_overlay)
	_guide_overlay.visible = false
	_guide_overlay.z_as_relative = true
	_guide_overlay.z_index = 105
	_guide_overlay.guide_toggled.connect(_on_guide_overlay_toggled)
	_guide_overlay.setup(_collect_guide_icons())


func _collect_guide_icons() -> Dictionary:
	var icons: Dictionary = {}
	var mode_keys: Dictionary = {
		BuildController.BuildMode.EXPAND_DECK: "expand",
		BuildController.BuildMode.BUILD_UPPER: "upper",
		BuildController.BuildMode.TOGGLE_FLOOR: "floor",
		BuildController.BuildMode.BUILD_LADDER: "ladder",
		BuildController.BuildMode.BUILD_PARTITION: "partition",
		BuildController.BuildMode.BUILD_PLATFORM: "platform",
		BuildController.BuildMode.CANTILEVER: "cantilever",
	}
	for mode_key: Variant in _tool_buttons.keys():
		var key_name: String = str(mode_keys.get(mode_key, ""))
		if key_name == "":
			continue
		var btn: Button = _tool_buttons[mode_key] as Button
		if btn != null and btn.icon != null:
			icons[key_name] = btn.icon
	for pair: Array in [["hull", "hud_icon_hull"], ["power", "hud_icon_power"], ["pump", "hud_icon_pump"], ["water", "hud_icon_water"]]:
		var tex: Texture2D = _get_hud_icon(str(pair[1]))
		if tex != null:
			icons[str(pair[0])] = tex
	return icons


func _on_guide_overlay_toggled(open: bool) -> void:
	gameplay_guide_toggled.emit(open)


func is_gameplay_guide_open() -> bool:
	return _guide_overlay != null and is_instance_valid(_guide_overlay) and _guide_overlay.visible


func get_gameplay_guide_button() -> Button:
	return _gameplay_guide_button


func get_gameplay_guide_panel() -> Control:
	return _guide_overlay


func open_gameplay_guide() -> void:
	_ensure_guide_overlay()
	if _guide_overlay == null:
		return
	if is_crew_dispatch_open():
		close_crew_dispatch()
	_guide_overlay.open_guide()


func close_gameplay_guide() -> void:
	if _guide_overlay == null or not is_instance_valid(_guide_overlay):
		return
	if _guide_overlay.visible:
		_guide_overlay.close_guide()


func toggle_gameplay_guide() -> void:
	if is_gameplay_guide_open():
		close_gameplay_guide()
	else:
		open_gameplay_guide()


## 模态弹窗/建造抽屉开启时同步暂停角色栏与羁绊徽章的悬停提示，关闭后恢复。
func set_hover_cards_suppressed(suppressed: bool) -> void:
	if _crew_strip != null:
		_crew_strip.set_tooltip_suppressed(suppressed)


func refresh_crew_strip() -> void:
	if _crew_strip != null:
		_crew_strip.refresh()


func get_crew_strip() -> HudCrewStrip:
	return _crew_strip


func _on_crew_stance_changed(stance_name: StringName) -> void:
	_crew_stance_name = stance_name
	_refresh_crew_stance_capsule()


func _on_companion_recruited(_card_id: StringName, display_name: String) -> void:
	_recruit_notice_text = "新同伴登船：%s" % display_name
	if _crew_system != null and _crew_system.get_companion_count() == 1 and not _dispatch_first_recruit_hint_done:
		_dispatch_first_recruit_hint_pending = true
	if _live_phase() == GameCycle.Phase.SUMMARY:
		# 结算阶段：登船提示进入黎明横幅独立一行，顶栏战报保持精简。
		if _dawn_recruit_notice_text == "":
			_dawn_recruit_notice_text = _recruit_notice_text
		elif not _dawn_recruit_notice_text.contains(display_name):
			_dawn_recruit_notice_text = "%s、%s" % [_dawn_recruit_notice_text, display_name]
		_refresh_alert()
	else:
		_hint_text = _consume_first_recruit_dispatch_hint(_recruit_notice_text)
		if _status_label != null and not _report_active:
			_status_label.add_theme_color_override("font_color", COLOR_ALIVE)
	_refresh_status()
	_refresh_crew_stance_capsule()
	if _crew_strip != null:
		_crew_strip.refresh()


## 以 GameCycle 真实阶段为准（同伴招募信号可能早于 HUD 自身的 phase_changed 回调到达）。
func _live_phase() -> int:
	return _cycle.phase if _cycle != null else _phase


func get_dawn_recruit_notice_text() -> String:
	return _dawn_recruit_notice_text


func get_status_label_rect() -> Rect2:
	return _status_label.get_global_rect() if _status_label != null else Rect2()


func get_crew_stance_button_rect() -> Rect2:
	return _crew_stance_button.get_global_rect() if _crew_stance_button != null else Rect2()


## 顶栏行容器的内容最小宽度是否超出可用宽度（超出即意味着右侧按钮被挤出或互相压叠）。
func is_status_row_overflowing() -> bool:
	if _row == null:
		return false
	return _row.get_combined_minimum_size().x > _row.size.x + 0.5


func _refresh_crew_stance_capsule() -> void:
	if _crew_stance_button == null:
		return
	var label: String = CrewSystem.stance_label_for_name(_crew_stance_name)
	_crew_stance_button.text = "指令: %s" % label
	var variant: String = ""
	if _crew_stance_name == CrewSystem.STANCE_REPAIR:
		variant = "active"
	UkiyoThemePack.apply_wood_button_variant(_crew_stance_button, variant, 12.0, 2.0)


func get_crew_stance_button() -> Button:
	return _crew_stance_button


func get_crew_stance_text() -> String:
	return _crew_stance_button.text if _crew_stance_button != null else ""


func get_recruit_notice_text() -> String:
	return _recruit_notice_text


# —— M3 Step 1 天气预告标签与预警横幅 ——

func _on_weather_forecast_changed(_card_id: StringName, card_data: Dictionary) -> void:
	_forecast_card_data = card_data.duplicate(true)
	_refresh_weather_label()


func _on_weather_state_changed(active: bool, _card_id: StringName, card_data: Dictionary) -> void:
	_weather_active = active
	_active_weather_data = card_data.duplicate(true) if active else {}
	_refresh_weather_label()


func _on_weather_warning(warning_text: String, _card_id: StringName, duration_sec: float) -> void:
	if _weather_warning_label == null:
		return
	var clean_text: String = warning_text.strip_edges()
	if clean_text == "":
		return
	_weather_warning_timer = maxf(duration_sec, 0.5)
	_weather_warning_label.text = "海况预警：%s" % clean_text
	_weather_warning_label.modulate.a = 1.0
	_weather_warning_label.visible = true
	_layout_weather_warning_banner()


func _layout_weather_warning_banner() -> void:
	if _weather_warning_label == null:
		return
	var base_top: float = get_total_height()
	if _alert_label != null and _alert_label.visible:
		base_top = _alert_label.get_rect().end.y + 6.0
	_weather_warning_label.offset_top = base_top
	_weather_warning_label.offset_bottom = base_top + ALERT_HEIGHT
	_layout_weather_badge()


func _tick_weather_warning(delta: float) -> void:
	if _weather_warning_timer <= 0.0 or delta <= 0.0:
		return
	_weather_warning_timer = maxf(_weather_warning_timer - delta, 0.0)
	if _weather_warning_label == null:
		return
	if _weather_warning_timer <= 0.0:
		_weather_warning_label.visible = false
		_weather_warning_label.text = ""
		_weather_warning_label.modulate.a = 1.0
		_layout_weather_badge()
	elif _weather_warning_timer < 0.6:
		_weather_warning_label.modulate.a = clampf(_weather_warning_timer / 0.6, 0.0, 1.0)
	else:
		_weather_warning_label.modulate.a = 1.0


func _clear_weather_warning() -> void:
	_weather_warning_timer = 0.0
	if _weather_warning_label != null:
		_weather_warning_label.visible = false
		_weather_warning_label.text = ""
		_weather_warning_label.modulate.a = 1.0
	_layout_weather_badge()


func _build_weather_badge() -> void:
	if _weather_label != null:
		return
	_weather_label = _make_label("", false, UkiyoThemePack.PAPER_TEXT)
	_weather_label.name = "WeatherForecastLabel"
	_weather_label.clip_text = false
	_weather_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_weather_label.theme_type_variation = &"CaptionLabel"
	var badge_sb: StyleBoxTexture = UkiyoThemePack.make_label_badge_style(
		Color(0.32, 0.24, 0.17, 0.98), Vector4(18.0, 3.0, 18.0, 3.0), 20.0
	)
	_weather_label.add_theme_stylebox_override("normal", badge_sb)
	_weather_label.visible = false
	add_child(_weather_label)
	_layout_weather_badge()


func _layout_weather_badge() -> void:
	if _weather_label == null:
		return
	var base_top: float = get_total_height() + 2.0
	if _alert_label != null and _alert_label.visible:
		base_top = maxf(base_top, _alert_label.get_rect().end.y + 12.0)
	if _weather_warning_label != null and _weather_warning_label.visible:
		base_top = maxf(base_top, _weather_warning_label.get_rect().end.y + 12.0)
	_weather_label.position = Vector2(ROW_SIDE_MARGIN, base_top)
	_weather_label.size = _weather_label.get_combined_minimum_size()
	_sync_ledger_toggle_layout()
	_reflow_upper_layout()


func _build_difficulty_badge() -> void:
	if _difficulty_label != null:
		return
	_difficulty_label = _make_label("", false, UkiyoThemePack.GOLD_TEXT)
	_difficulty_label.name = "DifficultyLabel"
	_difficulty_label.clip_text = false
	_difficulty_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_difficulty_label.theme_type_variation = &"CaptionLabel"
	var badge_sb: StyleBoxTexture = UkiyoThemePack.make_label_badge_style(
		Color(0.32, 0.24, 0.17, 0.98), Vector4(18.0, 3.0, 18.0, 3.0), 20.0
	)
	_difficulty_label.add_theme_stylebox_override("normal", badge_sb)
	add_child(_difficulty_label)
	set_difficulty(_difficulty_id)


func _layout_difficulty_badge() -> void:
	if _difficulty_label == null:
		return
	var base_top: float = get_total_height() + 2.0
	if _alert_label != null and _alert_label.visible:
		base_top = maxf(base_top, _alert_label.get_rect().end.y + 12.0)
	if _weather_warning_label != null and _weather_warning_label.visible:
		base_top = maxf(base_top, _weather_warning_label.get_rect().end.y + 12.0)
	if _space_warning_panel != null and _space_warning_panel.visible:
		base_top = maxf(base_top, _space_warning_panel.get_rect().end.y + 6.0)
	_difficulty_label.size = _difficulty_label.get_combined_minimum_size()
	var viewport_width: float = get_viewport().get_visible_rect().size.x if is_inside_tree() else 1280.0
	_difficulty_label.position = Vector2(
		maxf(ROW_SIDE_MARGIN, viewport_width - _difficulty_label.size.x - ROW_SIDE_MARGIN), base_top)


func set_difficulty(id: String) -> void:
	_difficulty_id = Difficulty.normalize_id(id)
	if _difficulty_label == null:
		return
	_difficulty_label.text = "难度 · " + Difficulty.display_name(_difficulty_id)
	_difficulty_label.tooltip_text = "%s（%s）" % [
		Difficulty.display_name(_difficulty_id), Difficulty.summary(_difficulty_id)]
	_layout_difficulty_badge()


func get_difficulty_text() -> String:
	return _difficulty_label.text if _difficulty_label != null else ""


func get_difficulty_id() -> String:
	return _difficulty_id


func _current_lookout_hint_text() -> String:
	if _crew_system == null:
		return ""
	var state: Dictionary = _crew_system.get_effective_fog_vision_state()
	if bool(state.get("active", false)) and bool(state.get("lookout_active", false)):
		return "高阁瞭望 · 雾中视野 +2"
	return ""


func _sync_weather_lookout_hint() -> void:
	if _weather_label == null or _crew_system == null or _weather_system == null:
		return
	var now_active: bool = _current_lookout_hint_text() != ""
	if now_active != _weather_lookout_hint_active:
		_refresh_weather_label()


func _refresh_weather_label() -> void:
	if _weather_label == null:
		return
	var lookout_hint: String = _current_lookout_hint_text()
	_weather_lookout_hint_active = lookout_hint != ""
	if _phase == GameCycle.Phase.SUMMARY:
		_weather_label.visible = false
		_weather_label.text = ""
		if _space_warning_panel != null:
			_space_warning_panel.visible = false
		return
	if _weather_system != null:
		var multi_ids := _weather_system.get_active_card_ids() if (_phase == GameCycle.Phase.NIGHT and _weather_system.is_active()) else _weather_system.get_forecast_card_ids()
		if multi_ids.size() >= 2:
			var cards := _weather_system.get_active_effective_cards() if (_phase == GameCycle.Phase.NIGHT and _weather_system.is_active()) else _weather_system.get_forecast_effective_cards()
			var names := PackedStringArray()
			for c: Dictionary in cards:
				names.append(str(c.get("name", "")))
			_weather_label.text = ("今晚海况：%s" % "+".join(names)) if _phase == GameCycle.Phase.DAY else ("复合海况：%s" % "+".join(names))
			if voyage_title != "" and _phase == GameCycle.Phase.DAY:
				_weather_label.text = voyage_title + " · " + "+".join(names)
			elif peak_night:
				_weather_label.text += "【高潮夜·保底奖玉】"
			var compound_tip: String = _weather_system.get_compound_tooltip_text()
			if lookout_hint != "":
				compound_tip = (compound_tip + "\n" + lookout_hint) if compound_tip != "" else lookout_hint
			_weather_label.tooltip_text = compound_tip
			_weather_label.add_theme_color_override("font_color", UkiyoThemePack.GOLD_TEXT)
			_weather_label.visible = true
			_layout_weather_badge()
			return
	var data: Dictionary = _active_weather_data \
		if (_phase == GameCycle.Phase.NIGHT and _weather_active and not _active_weather_data.is_empty()) \
		else _forecast_card_data
	if data.is_empty():
		_weather_label.visible = false
		_weather_label.text = ""
		return
	var w_name: String = str(data.get("name", "")).strip_edges()
	var w_tag: String = str(data.get("short_tag", "")).strip_edges()
	var w_desc: String = str(data.get("description", "")).strip_edges()
	if w_name == "":
		_weather_label.visible = false
		_weather_label.text = ""
		return
	if _phase == GameCycle.Phase.DAY:
		_weather_label.text = "今晚海况：%s" % w_name
	else:
		_weather_label.text = "海况：%s" % w_name
	if voyage_title != "":
		_weather_label.text = voyage_title + " · " + w_name
	elif peak_night:
		_weather_label.text += "【高潮夜·保底奖玉】"
	var weather_tip: String = ("%s：%s" % [w_name, w_desc]) if w_desc != "" else w_name
	if lookout_hint != "":
		weather_tip = (weather_tip + "\n" + lookout_hint) if weather_tip != "" else lookout_hint
	_weather_label.tooltip_text = weather_tip
	var tint: Color = UkiyoThemePack.GOLD_TEXT if peak_night else UkiyoThemePack.PAPER_TEXT
	_weather_label.add_theme_color_override("font_color", tint)
	_weather_label.visible = true
	_layout_weather_badge()


func is_weather_label_clipped() -> bool:
	if _weather_label == null or not _weather_label.visible:
		return false
	return _weather_label.size.x + 0.5 < _weather_label.get_combined_minimum_size().x


func get_weather_label_rect() -> Rect2:
	if _weather_label == null:
		return Rect2()
	return _weather_label.get_global_rect()


func is_weather_label_visible() -> bool:
	return _weather_label != null and _weather_label.visible


func get_weather_label_text() -> String:
	return _weather_label.text if _weather_label != null else ""


func get_weather_tooltip_text() -> String:
	return _weather_label.tooltip_text if _weather_label != null else ""


func is_weather_warning_visible() -> bool:
	return _weather_warning_label != null and _weather_warning_label.visible


func get_weather_warning_text() -> String:
	return _weather_warning_label.text if _weather_warning_label != null else ""


func _exit_tree() -> void:
	_unbind_undo_stack()
	if EventBus.phase_changed.is_connected(_on_phase_changed):
		EventBus.phase_changed.disconnect(_on_phase_changed)
	if EventBus.day_started.is_connected(_on_day_started):
		EventBus.day_started.disconnect(_on_day_started)
	if EventBus.night_started.is_connected(_on_day_started):
		EventBus.night_started.disconnect(_on_day_started)
	if EventBus.summary_started.is_connected(_on_day_started):
		EventBus.summary_started.disconnect(_on_day_started)
	if EventBus.block_selection_changed.is_connected(_on_selection_changed):
		EventBus.block_selection_changed.disconnect(_on_selection_changed)
	if EventBus.placement_rejected.is_connected(_on_placement_rejected):
		EventBus.placement_rejected.disconnect(_on_placement_rejected)
	if EventBus.hull_changed.is_connected(_on_hull_changed):
		EventBus.hull_changed.disconnect(_on_hull_changed)
	if EventBus.night_report.is_connected(_on_night_report):
		EventBus.night_report.disconnect(_on_night_report)
	if EventBus.scrap_changed.is_connected(_on_scrap_changed):
		EventBus.scrap_changed.disconnect(_on_scrap_changed)
	if EventBus.spirit_jade_changed.is_connected(_on_spirit_jade_changed):
		EventBus.spirit_jade_changed.disconnect(_on_spirit_jade_changed)
	if EventBus.flood_updated.is_connected(_sync_power_alert):
		EventBus.flood_updated.disconnect(_sync_power_alert)
	if EventBus.event_toast.is_connected(_on_event_toast):
		EventBus.event_toast.disconnect(_on_event_toast)
	if EventBus.build_preview_changed.is_connected(_on_build_preview_changed):
		EventBus.build_preview_changed.disconnect(_on_build_preview_changed)
	if EventBus.build_preview_warning_changed.is_connected(_on_build_preview_warning_changed):
		EventBus.build_preview_warning_changed.disconnect(_on_build_preview_warning_changed)
	if EventBus.placement_rejected_detail.is_connected(_on_placement_rejected_detail):
		EventBus.placement_rejected_detail.disconnect(_on_placement_rejected_detail)
	if EventBus.breaker_tripped.is_connected(_on_breaker_tripped):
		EventBus.breaker_tripped.disconnect(_on_breaker_tripped)
	if EventBus.breaker_reset.is_connected(_on_breaker_reset):
		EventBus.breaker_reset.disconnect(_on_breaker_reset)
	if EventBus.overload_buffer_updated.is_connected(_on_overload_buffer_updated):
		EventBus.overload_buffer_updated.disconnect(_on_overload_buffer_updated)
	if EventBus.build_mode_changed.is_connected(_on_build_mode_changed):
		EventBus.build_mode_changed.disconnect(_on_build_mode_changed)
	if EventBus.move_hint_changed.is_connected(_on_move_hint_changed):
		EventBus.move_hint_changed.disconnect(_on_move_hint_changed)
	if EventBus.camera_mode_changed.is_connected(_on_camera_mode_changed):
		EventBus.camera_mode_changed.disconnect(_on_camera_mode_changed)
	if EventBus.camera_zoom_changed.is_connected(_on_camera_zoom_changed):
		EventBus.camera_zoom_changed.disconnect(_on_camera_zoom_changed)
	if EventBus.crew_stance_changed.is_connected(_on_crew_stance_changed):
		EventBus.crew_stance_changed.disconnect(_on_crew_stance_changed)
	if EventBus.companion_recruited.is_connected(_on_companion_recruited):
		EventBus.companion_recruited.disconnect(_on_companion_recruited)
	if EventBus.hazard_spawned.is_connected(_on_hazard_count_changed):
		EventBus.hazard_spawned.disconnect(_on_hazard_count_changed)
	if EventBus.hazard_resolved.is_connected(_on_hazard_count_changed):
		EventBus.hazard_resolved.disconnect(_on_hazard_count_changed)
	if EventBus.weather_forecast_changed.is_connected(_on_weather_forecast_changed):
		EventBus.weather_forecast_changed.disconnect(_on_weather_forecast_changed)
	if EventBus.weather_state_changed.is_connected(_on_weather_state_changed):
		EventBus.weather_state_changed.disconnect(_on_weather_state_changed)
	if EventBus.weather_warning.is_connected(_on_weather_warning):
		EventBus.weather_warning.disconnect(_on_weather_warning)
	if EventBus.event_option_resolved.is_connected(_on_event_state_updated):
		EventBus.event_option_resolved.disconnect(_on_event_state_updated)
	if EventBus.event_modal_closed.is_connected(_on_event_state_updated_closed):
		EventBus.event_modal_closed.disconnect(_on_event_state_updated_closed)

func export_report() -> Dictionary:
	return {"report": _report_text, "active": _report_active, "dawn": _dawn_summary_text,
		"crew": _dawn_crew_summary_text, "damaged": _dawn_flood_damaged, "jade": _dawn_jade_reward_text,
		"recruit": _dawn_recruit_notice_text, "summary": _dawn_summary_active}


func refresh_loaded_phase(report: Dictionary) -> void:
	_clear_weather_warning()
	_on_day_started(_cycle.day_index)
	_on_phase_changed(_cycle.phase, _phase)
	_update_main_button_text()
	_report_text = report.report
	_report_active = report.active
	_dawn_summary_text = report.dawn
	_dawn_crew_summary_text = report.crew
	_dawn_flood_damaged = report.damaged
	_dawn_jade_reward_text = report.jade
	_dawn_recruit_notice_text = report.recruit
	_dawn_summary_active = report.summary
	_refresh_alert()


# —— 第 21b 棒：5 秒结构化空间预警与应急指挥条 ——

func _build_space_warning_ui() -> void:
	if _space_warning_panel != null:
		return
	_space_warning_panel = PanelContainer.new()
	_space_warning_panel.name = "SpaceWeatherWarningPanel"
	_space_warning_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_space_warning_panel.z_index = 82
	_space_warning_panel.visible = false
	var sb: StyleBoxTexture = UkiyoThemePack.make_cedar_panel_style(28.0, Vector4(8.0, 4.0, 8.0, 4.0))
	_space_warning_panel.add_theme_stylebox_override("panel", sb)
	add_child(_space_warning_panel)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	_space_warning_panel.add_child(vb)
	for i: int in range(2):
		var line := Label.new()
		line.name = "SpaceWarningLine%d" % (i + 1)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_font_size_override("font_size", 12)
		line.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78, 1.0))
		line.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02, 0.95))
		line.add_theme_constant_override("outline_size", 2)
		vb.add_child(line)
		_space_warning_lines.append(line)

	_command_bar = HBoxContainer.new()
	_command_bar.name = "CommandBar"
	_command_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_command_bar.add_theme_constant_override("separation", 4)
	_command_bar.z_index = 83
	_command_bar.visible = false
	add_child(_command_bar)
	_command_focus_btn = _make_button("重点抢险")
	_command_focus_btn.name = "CommandFocusButton"
	_command_focus_btn.theme_type_variation = &"CaptionButton"
	_command_focus_btn.custom_minimum_size = Vector2(72.0, 28.0)
	_command_focus_btn.focus_mode = Control.FOCUS_NONE
	_command_focus_btn.tooltip_text = "选择舱室集中抢险（快捷键 1）；夜间暂停时先暂存草案，恢复运行再提交"
	_command_focus_btn.pressed.connect(func() -> void:
		if _command_host != null and _command_host.has_method("on_command_focus_button_pressed"):
			_command_host.call("on_command_focus_button_pressed"))
	_command_bar.add_child(_command_focus_btn)
	_command_power_btn = _make_button("应急保电")
	_command_power_btn.name = "CommandPowerButton"
	_command_power_btn.theme_type_variation = &"CaptionButton"
	_command_power_btn.custom_minimum_size = Vector2(72.0, 28.0)
	_command_power_btn.focus_mode = Control.FOCUS_NONE
	_command_power_btn.tooltip_text = "优先处理预警电源或影响排水的故障电源（快捷键 2）"
	_command_power_btn.pressed.connect(func() -> void:
		if _command_host != null and _command_host.has_method("on_command_power_button_pressed"):
			_command_host.call("on_command_power_button_pressed"))
	_command_bar.add_child(_command_power_btn)
	_command_uses_label = Label.new()
	_command_uses_label.name = "CommandUsesLabel"
	_command_uses_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_command_uses_label.text = "0/2"
	_command_uses_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_command_uses_label.add_theme_font_size_override("font_size", 12)
	_command_uses_label.add_theme_color_override("font_color", UkiyoThemePack.PAPER_TEXT)
	_command_uses_label.add_theme_color_override("font_outline_color", UkiyoThemePack.OUTLINE_INK)
	_command_uses_label.add_theme_constant_override("outline_size", 2)
	_command_bar.add_child(_command_uses_label)

	_command_feedback_label = Label.new()
	_command_feedback_label.name = "CommandFeedbackLabel"
	_command_feedback_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_command_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_command_feedback_label.add_theme_font_size_override("font_size", 12)
	_command_feedback_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.70, 1.0))
	_command_feedback_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_command_feedback_label.add_theme_constant_override("outline_size", 3)
	_command_feedback_label.visible = false
	_command_feedback_label.z_index = 84
	add_child(_command_feedback_label)


func bind_weather_system(weather: WeatherSystem) -> void:
	_weather_system = weather
	_refresh_weather_label()
	advance_structured_warnings(0.0)


func bind_command_host(host: Node) -> void:
	_command_host = host


func bind_ledger(ledger: Node) -> void:
	_ledger = ledger as Control
	_ledger_toggle_button = null
	_refresh_ledger_toggle_ref()
	_layout_weather_badge()


func _refresh_ledger_toggle_ref() -> Control:
	if _ledger_toggle_button != null and is_instance_valid(_ledger_toggle_button):
		return _ledger_toggle_button
	if _ledger == null or not is_instance_valid(_ledger):
		_ledger = get_node_or_null("HudLedger") as Control
	if _ledger != null:
		if _ledger.has_method("get_toggle_button"):
			_ledger_toggle_button = _ledger.call("get_toggle_button") as Control
		if _ledger_toggle_button == null:
			_ledger_toggle_button = _ledger.find_child("LedgerToggleButton", true, false) as Control
	return _ledger_toggle_button


## 将 HudLedger 内按钮的底边换算到 HUD（CanvasLayer）坐标系，供预警面板避让。
func _ledger_toggle_bottom_in_hud_space() -> float:
	var btn: Control = _refresh_ledger_toggle_ref()
	if btn == null or not is_instance_valid(btn) or not btn.is_visible_in_tree():
		return -1.0
	var ledger: Control = _ledger
	if ledger == null or not is_instance_valid(ledger):
		return -1.0
	if btn.size.y <= 0.0 and btn.get_combined_minimum_size().y <= 0.0:
		return -1.0
	var layer_inv: Transform2D = get_final_transform().affine_inverse()
	var ledger_origin_hud: Vector2 = layer_inv * ledger.get_global_transform().origin
	var effective_h: float = maxf(btn.size.y, btn.get_combined_minimum_size().y)
	return ledger_origin_hud.y + btn.position.y + effective_h


func _sync_ledger_toggle_layout() -> void:
	if _ledger == null or not is_instance_valid(_ledger):
		_ledger = get_node_or_null("HudLedger") as Control
	if _ledger != null and _ledger.has_method("sync_toggle_layout"):
		_ledger.call("sync_toggle_layout")


func _reflow_upper_layout() -> void:
	_layout_space_warning_panel()
	_layout_difficulty_badge()
	_layout_command_bar()
	_layout_build_drawer()


func _layout_build_drawer() -> void:
	if drawer == null:
		return
	var target_top: float = SpecialBuildDrawer.DRAWER_TOP
	var ledger_bottom: float = _ledger_toggle_bottom_in_hud_space()
	if ledger_bottom >= 0.0:
		target_top = ledger_bottom + 6.0
	drawer.set_drawer_top(target_top)


func on_ledger_toggle_layout_changed() -> void:
	_reflow_upper_layout()


func _layout_space_warning_panel() -> void:
	if _space_warning_panel == null:
		return
	var base_top: float = get_total_height() + 2.0
	if _alert_label != null and _alert_label.visible:
		base_top = maxf(base_top, _alert_label.get_rect().end.y + 6.0)
	if _weather_warning_label != null and _weather_warning_label.visible:
		base_top = maxf(base_top, _weather_warning_label.get_rect().end.y + 6.0)
	if _weather_label != null and _weather_label.visible:
		base_top = maxf(base_top, _weather_label.get_rect().end.y + 6.0)
	var ledger_bottom_hud: float = _ledger_toggle_bottom_in_hud_space()
	if ledger_bottom_hud >= 0.0:
		base_top = maxf(base_top, ledger_bottom_hud + 6.0)
	var vp_w: float = get_viewport().get_visible_rect().size.x if is_inside_tree() else 1280.0
	var target_w: float = minf(460.0, maxf(240.0, vp_w - 230.0))
	var min_h: float = _space_warning_panel.get_combined_minimum_size().y
	var stable_h: float = maxf(min_h, _space_warning_panel.size.y)
	_space_warning_panel.position = Vector2(ROW_SIDE_MARGIN, base_top)
	_space_warning_panel.size = Vector2(target_w, stable_h)


func advance_structured_warnings(sim_dt: float) -> void:
	if _space_warning_panel == null:
		return
	if _phase != GameCycle.Phase.NIGHT:
		_space_warning_panel.visible = false
		_layout_weather_badge()
		return
	var source: Array[Dictionary] = []
	if _weather_system != null:
		source = _weather_system.get_structured_warnings()
	else:
		source = _space_warning_items.duplicate(true)
	if sim_dt <= 0.0 and source.is_empty() and not _space_warning_items.is_empty():
		source = _space_warning_items.duplicate(true)
	# 同类型、同方位且同一时间窗口内的多条预警合并为一行并标明数量（如 ×2），腾出第 2 行给其他方位。
	source = aggregate_space_warning_items(source)

	var kept: Array[Dictionary] = []
	var seen_local: Dictionary = {}
	for item: Dictionary in source:
		if kept.size() >= 2:
			break
		var wid := str(item.get("warning_id", ""))
		if wid == "":
			continue
		var model_rem := maxf(float(item.get("remaining_sec", 0.0)), 0.0)
		var persistent := bool(item.get("persistent", false))
		var local_rem := model_rem
		if _space_local_remaining.has(wid):
			var prev := float(_space_local_remaining[wid])
			local_rem = prev if sim_dt <= 0.0 else minf(maxf(prev - sim_dt, 0.0), model_rem)
		if not persistent and local_rem <= 0.0 and sim_dt > 0.0:
			continue
		_space_local_remaining[wid] = local_rem
		seen_local[wid] = true
		var copy := item.duplicate(true)
		copy["display_remaining_sec"] = local_rem
		kept.append(copy)
	for k: Variant in _space_local_remaining.keys():
		if not seen_local.has(k):
			_space_local_remaining.erase(k)
	_space_warning_items = kept
	for i: int in range(_space_warning_lines.size()):
		var line: Label = _space_warning_lines[i]
		if i < kept.size():
			var it: Dictionary = kept[i]
			var loc := str(it.get("location_label", "舱室"))
			var merged_count := maxi(int(it.get("count", 1)), 1)
			if merged_count > 1:
				loc = "%s ×%d" % [loc, merged_count]
			if bool(it.get("persistent", false)):
				line.text = "%s · %s" % [loc, str(it.get("description", "持续风险"))]
			else:
				line.text = "%s · %.1f 秒后：%s" % [loc, float(it.get("display_remaining_sec", 0.0)), str(it.get("description", "海况冲击"))]
			line.visible = true
		else:
			line.text = ""
			line.visible = false
	_space_warning_panel.visible = not kept.is_empty()
	_layout_weather_badge()


const SPACE_WARNING_MERGE_WINDOW_SEC: float = 0.5


## 空间预警聚合：同类型 + 同方位标签 + 同一时间窗口（剩余秒差 <= 0.5s；持续风险恒合并）合并为单条，
## 结果条目带 count 与 merged_warning_ids，供预警栏单行显示 "方位 ×N"。
func aggregate_space_warning_items(items: Array[Dictionary]) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for item: Dictionary in items:
		var wid := str(item.get("warning_id", ""))
		if wid == "":
			continue
		var kind_key := str(item.get("kind", item.get("visual", "")))
		var loc_key := str(item.get("location_label", ""))
		var persistent := bool(item.get("persistent", false))
		var rem := maxf(float(item.get("remaining_sec", 0.0)), 0.0)
		var item_count := maxi(int(item.get("count", 1)), 1)
		var merged := false
		for g: Dictionary in groups:
			if str(g["kind"]) != kind_key or str(g["location"]) != loc_key or bool(g["persistent"]) != persistent:
				continue
			if persistent or absf(float(g["remaining_sec"]) - rem) <= SPACE_WARNING_MERGE_WINDOW_SEC:
				(g["items"] as Array).append(item)
				g["count"] = int(g["count"]) + item_count
				if not persistent:
					g["remaining_sec"] = minf(float(g["remaining_sec"]), rem)
				merged = true
				break
		if not merged:
			groups.append({
				"kind": kind_key, "location": loc_key, "persistent": persistent,
				"remaining_sec": rem, "count": item_count, "items": [item],
			})
	var out: Array[Dictionary] = []
	for g2: Dictionary in groups:
		var members: Array = g2["items"] as Array
		var first: Dictionary = (members[0] as Dictionary).duplicate(true)
		first["count"] = int(g2["count"])
		if members.size() > 1:
			var ids: Array[String] = []
			for m: Variant in members:
				var md: Dictionary = m as Dictionary
				var existing_ids: Variant = md.get("merged_warning_ids", null)
				if existing_ids is Array:
					for eid: Variant in existing_ids as Array:
						ids.append(str(eid))
				else:
					ids.append(str(md.get("warning_id", "")))
			first["merged_warning_ids"] = ids
		out.append(first)
	return out


func is_space_warning_visible() -> bool:
	return _space_warning_panel != null and _space_warning_panel.visible


func get_space_warning_text() -> String:
	var parts := PackedStringArray()
	for line: Label in _space_warning_lines:
		if line != null and line.visible and line.text != "":
			parts.append(line.text)
	return " | ".join(parts)


func get_space_warning_panel() -> PanelContainer:
	return _space_warning_panel


func get_space_warning_items() -> Array[Dictionary]:
	return _space_warning_items.duplicate(true)


func set_space_warnings_for_test(items: Array[Dictionary]) -> void:
	_space_warning_items = items.duplicate(true)
	_space_local_remaining.clear()
	for it: Dictionary in _space_warning_items:
		_space_local_remaining[str(it.get("warning_id", ""))] = float(it.get("remaining_sec", 0.0))
	advance_structured_warnings(0.0)


func refresh_command_bar() -> void:
	if _command_bar == null:
		return
	var is_night_now := _phase == GameCycle.Phase.NIGHT and (_command_host == null or str(_command_host.get("voyage").run_state) == "running")
	_command_bar.visible = is_night_now
	if not is_night_now:
		return
	var uses_now := 0
	var uses_max := 0
	var cd := 0.0
	var active_rem := 0.0
	var armed := false
	var draft_text := ""
	if _command_host != null:
		if _command_host.has_method("get_emergency_command_status"):
			var st: Dictionary = _command_host.call("get_emergency_command_status")
			uses_now = int(st.get("uses_remaining", 0))
			uses_max = int(st.get("uses_max", 0))
			cd = float(st.get("cooldown_remaining", 0.0))
			active_rem = float(st.get("active_remaining", 0.0))
		armed = str(_command_host.get("_command_arm_kind")) != ""
		draft_text = str(_command_host.get("_command_draft_summary"))
	_command_uses_label.text = "%d/%d" % [uses_now, uses_max]
	_command_focus_btn.modulate = Color(1.0, 0.88, 0.45, 1.0) if armed else Color.WHITE
	_command_focus_btn.tooltip_text = "选择舱室重点抢险（快捷键 1）。剩余 %d/%d；冷却 %.1f 秒" % [uses_now, uses_max, cd]
	if active_rem > 0.0:
		_command_power_btn.tooltip_text = "应急保电执行中（剩余 %.1f 秒）" % active_rem
	elif cd > 0.0:
		_command_power_btn.tooltip_text = "应急保电（冷却剩余 %.1f 秒）" % cd
	else:
		_command_power_btn.tooltip_text = "应急保电：锁定预警电源或影响排水的故障电源（快捷键 2）"
	_layout_command_bar()


## 第 22 棒：仅 HUD 消费的展厅进水提醒（绝不进入 WeatherSystem 或 EmergencyCommandSystem 公开预警列表）。
func show_gallery_alert(comp_id: int, level: float, alert_kind: StringName) -> void:
	var msg: String = ""
	if alert_kind == &"wet":
		msg = ArtworkSystem.WET_HINT_TEXT
	else:
		msg = "展厅水位偏高（当前 %.1f%%），进水继续画作效果将暂时失效" % level
		var uses_now: int = 0
		if _command_host != null and _command_host.has_method("get_emergency_command_status"):
			var st: Dictionary = _command_host.call("get_emergency_command_status")
			uses_now = int(st.get("uses_remaining", 0))
		if uses_now > 0:
			msg += "，可下达重点抢险（剩余 %d 次）" % uses_now
		else:
			msg += "，应急指挥次数已耗尽"
	_last_gallery_alert = {"comp_id": comp_id, "level": level, "kind": String(alert_kind), "text": msg}
	show_artwork_toast(msg, 5.0)


func get_last_gallery_alert() -> Dictionary:
	return _last_gallery_alert.duplicate(true)

func _layout_command_bar() -> void:
	if _command_bar == null or not _command_bar.visible:
		return
	_command_bar.reset_size()
	var vp_w: float = get_viewport().get_visible_rect().size.x if is_inside_tree() else 1280.0
	var w: float = _command_bar.get_combined_minimum_size().x
	var y := get_total_height() + 4.0
	if _difficulty_label != null and _difficulty_label.visible:
		y = maxf(y, _difficulty_label.get_rect().end.y + 6.0)
	_command_bar.position = Vector2(maxf(ROW_SIDE_MARGIN, vp_w - w - ROW_SIDE_MARGIN), y)
	_command_bar.size = Vector2(w, 28.0)
	if _command_feedback_label != null and _command_feedback_label.visible:
		_command_feedback_label.position = Vector2(maxf(ROW_SIDE_MARGIN, vp_w - 360.0 - ROW_SIDE_MARGIN), y + 30.0)
		_command_feedback_label.size = Vector2(minf(360.0, vp_w - 2.0 * ROW_SIDE_MARGIN), 20.0)


func show_command_feedback(message: String, positive: bool = true, duration_sec: float = 4.0) -> void:
	if _command_feedback_label == null:
		return
	_command_feedback_label.text = message.strip_edges()
	_command_feedback_label.add_theme_color_override("font_color", Color(0.82, 1.0, 0.86) if positive else Color(1.0, 0.78, 0.48))
	_command_feedback_timer = maxf(duration_sec, 0.5)
	_command_feedback_label.visible = true
	_layout_command_bar()


func get_command_feedback_text() -> String:
	return _command_feedback_label.text if _command_feedback_label != null and _command_feedback_label.visible else ""


func _tick_command_feedback(delta: float) -> void:
	if _command_feedback_label == null or not _command_feedback_label.visible:
		return
	_command_feedback_timer = maxf(_command_feedback_timer - delta, 0.0)
	if _command_feedback_timer <= 0.0:
		_command_feedback_label.visible = false
	_layout_command_bar()
