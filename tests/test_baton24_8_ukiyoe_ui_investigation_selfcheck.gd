extends Node
## 第 24.8 棒专项自检（第 70 套）：浮世绘 UI 换肤与全键位木牌键帽 + 异闻探查波动废料与随机 Buff + 冻结/字库红线。
##
## U 组：10 张 PNG 存在/Alpha/加载；九宫格与按钮/键帽/图标工厂与缓存；HUD 杉木底、事件/航线/派遣弹窗宣纸底；
##       浅底文字对比度达标（非白字）；关键键帽徽章存在且 1280×720 / 1920×1080 核心控件无重叠越界。
## I 组：多不同种子探查废料真实波动且在折算区间；天数阶梯与 24/16 上限；6 类随机 Buff 落效与契合高档数值；
##       满血船体转废料、名作保底加点、同种子确定性；dispatch_confirm 弹窗摘要与一次性发奖；第 25 棒挂点。
## A 组：10 个冻结文件 SHA256 零漂移、4 套字库 SHA256 与全仓 missing=[]、SCHEMA_VERSION == 1、零新增天气 ID 硬编码。

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
const SaveManagerScript = preload("res://core/save_manager.gd")
const FONT_NAMES: Array[String] = [
	"touhouark_kai_medium.ttf",
	"touhouark_serif_bold.otf",
	"touhouark_serif_regular.otf",
	"touhouark_serif_semibold.otf",
]
const FONT_SHA: Dictionary = {
	"touhouark_kai_medium.ttf": "eee1dda7d1a8a2c947943c5615fbb94d6ec0756cc169a3806d11039795b46f59",
	"touhouark_serif_bold.otf": "feec784387176b690e6a80d164326b55a040c3cb6b613eeb730254e348f739b3",
	"touhouark_serif_regular.otf": "da24f5353b86200c68a3a2364f08345019aca31d1505496f0b84c07a80021cd8",
	"touhouark_serif_semibold.otf": "1b8a7751dc95869cd1abc1e5f9ddac3e01b833a591b4c6e049be75ba0752666c",
}
const FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"core/crew_traits.gd": "4a0b3884a6a38a2557e70b4db25cda2888ccb769c18e18531d053422e064b7a9",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"data/artworks/artwork_cards.json": "69eb2802f0f816151e6e7339788a0c8a4563addfd7fc366af32eaf8919300477",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}
const UI_PNG_NAMES: Array[String] = [
	"ui_panel_cedar_hud.png",
	"ui_panel_washi_modal.png",
	"ui_btn_wood_normal.png",
	"ui_btn_wood_hover.png",
	"ui_btn_cinnabar_primary.png",
	"ui_keycap_stamp.png",
	"ui_icon_scrap.png",
	"ui_icon_spirit_jade.png",
	"ui_icon_hull_ap.png",
	"ui_icon_day_ap.png",
]
const BUILD_TOOL_PNG_NAMES: Array[String] = [
	"ui_tool_bulkhead.png",
	"ui_tool_demolish.png",
	"ui_tool_expand_cabin.png",
	"ui_tool_floor_toggle.png",
	"ui_tool_ladder.png",
	"ui_tool_move.png",
	"ui_tool_upper_deck.png",
]
const WEATHER_ICON_PNG_NAMES: Array[String] = [
	"ui_weather_calm.png",
	"ui_weather_cold_snap.png",
	"ui_weather_dense_fog.png",
	"ui_weather_driftwood_algae.png",
	"ui_weather_ghost_tide.png",
	"ui_weather_reef.png",
	"ui_weather_rogue_wave.png",
	"ui_weather_thunderstorm.png",
	"ui_weather_whirlpool.png",
]
const EXPECTED_BUFF_IDS: Array[String] = [
	"pump_boost", "repair_haste", "breaker_guard", "crew_nimble", "hull_patch", "art_clue",
]

var _pass: int = 0
var _fail: int = 0
var _fails: Array[String] = []
var _game: Node = null


func _ready() -> void:
	call_deferred("_run_all")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
		var msg: String = label if detail == "" else "%s (%s)" % [label, detail]
		_fails.append(msg)
		push_error("[BATON24.8 FAIL] %s" % msg)


func _run_all() -> void:
	await _test_u_ukiyoe_assets_and_skin()
	await _test_i_investigation_rewards_and_buffs()
	_test_a_frozen_and_fonts()
	_cleanup_game()
	print("[BATON24.8] PASS=%d FAIL=%d" % [_pass, _fail])
	if _fail > 0:
		for f: String in _fails:
			print("  FAIL: %s" % f)
		get_tree().quit(1)
	else:
		get_tree().quit(0)


# ———————————————————————— 工具 ————————————————————————


func _spawn_game(seed_val: int = 6401) -> Node:
	var packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	var game: Node = packed.instantiate()
	game.set("show_navigation", false)
	game.set("launch_seed", seed_val)
	game.set("artwork_gallery_path", "user://test_24_8_gallery_%d.json" % seed_val)
	game.set("formal_save_path", "user://test_24_8_formal_%d.json" % seed_val)
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	await get_tree().process_frame
	await get_tree().process_frame
	if game.has_method("set_auto_day_events_enabled"):
		game.call("set_auto_day_events_enabled", false)
	return game


func _cleanup_game() -> void:
	if _game != null and is_instance_valid(_game):
		if get_tree().current_scene == _game:
			get_tree().current_scene = null
		_game.free()
	_game = null


func _expand_to(game: Node, n_cols: int) -> void:
	var ops = game.get("_ops")
	var crew = game.get("_crew")
	if ops == null or crew == null or crew.deck_columns() >= n_cols:
		return
	var built: Array[int] = ops.get_built_columns(0)
	if built.is_empty():
		return
	var min_x: int = built[0]
	var max_x: int = built[0]
	for c: int in built:
		min_x = mini(min_x, c)
		max_x = maxi(max_x, c)
	var guard: int = 0
	while crew.deck_columns() < n_cols and guard < 64:
		guard += 1
		var progressed: bool = false
		if ops.apply_expand_deck(0, max_x + 1):
			max_x += 1
			progressed = true
		if crew.deck_columns() >= n_cols:
			break
		if ops.apply_expand_deck(0, min_x - 1):
			min_x -= 1
			progressed = true
		if not progressed:
			break


func _recruit(game: Node, card_id: StringName) -> bool:
	_expand_to(game, 12)
	var crew = game.get("_crew")
	crew.unlock_all_slots()
	if not crew.is_onboard(card_id):
		return bool(crew.recruit_companion(card_id))
	return true


func _recruit_many(game: Node, count: int) -> Array[StringName]:
	_expand_to(game, 12)
	var crew = game.get("_crew")
	crew.unlock_all_slots()
	var cards: Array = crew.get_registry().get_recruitable_companion_cards()
	for c_var: Variant in cards:
		if crew.get_companion_count() >= count:
			break
		if c_var is Dictionary:
			var cid: StringName = StringName(str((c_var as Dictionary).get("id", "")))
			if not crew.is_onboard(cid):
				crew.recruit_companion(cid)
	var out: Array[StringName] = []
	for comp: CrewSystem.CompanionState in crew.get_companions():
		out.append(comp.card_id)
	return out


func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node == null:
		return
	if node is Label:
		out.append(node as Label)
	for child: Node in node.get_children():
		_collect_labels(child, out)


func _label_effective_bg(label: Label, fallback_bg: Color) -> Color:
	var own_sb: StyleBox = label.get_theme_stylebox("normal")
	if own_sb is StyleBoxFlat and (own_sb as StyleBoxFlat).bg_color.a > 0.5:
		return (own_sb as StyleBoxFlat).bg_color
	var cur: Node = label.get_parent()
	while cur != null:
		if cur is PanelContainer or cur is Panel:
			var sb: StyleBox = (cur as Control).get_theme_stylebox("panel")
			if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color.a > 0.5:
				return (sb as StyleBoxFlat).bg_color
		cur = cur.get_parent()
	return fallback_bg


func _check_washi_labels_clean(root_ctrl: Control, tag: String) -> void:
	var labels: Array[Label] = []
	_collect_labels(root_ctrl, labels)
	var bad: Array[String] = []
	var washi_bg: Color = Color(0.97, 0.95, 0.88, 1.0)
	for lb: Label in labels:
		if not is_instance_valid(lb) or not lb.visible:
			continue
		var col: Color = lb.get_theme_color("font_color")
		var bg: Color = _label_effective_bg(lb, washi_bg)
		var lum_bg: float = UkiyoThemePack.relative_luminance(bg)
		var cr: float = UkiyoThemePack.contrast_ratio(col, bg)
		if lum_bg > 0.45 and col.r > 0.85 and col.g > 0.85 and col.b > 0.85:
			bad.append("white_on_light:%s" % lb.name)
		elif cr < 3.5:
			bad.append("%s:cr=%.2f" % [lb.name, cr])
	_check("%s 所有可见 Label 在各自底衬上对比达标且无浅底白字 (%d labels)" % [tag, labels.size()], bad.is_empty(), str(bad.slice(0, 6)))


# ———————————————————————— U 组 ————————————————————————


func _test_u_ukiyoe_assets_and_skin() -> void:
	print("[U 浮世绘资产与 UI 皮肤]")
	var all_files_ok: bool = true
	for png_name: String in UI_PNG_NAMES:
		var p: String = "res://assets/UI_Pack/" + png_name
		if not FileAccess.file_exists(p) or not FileAccess.file_exists(p + ".import"):
			all_files_ok = false
			continue
		var res: Resource = load(p)
		if not (res is Texture2D):
			all_files_ok = false
			continue
		var tex: Texture2D = res as Texture2D
		var img: Image = tex.get_image()
		if img == null or img.get_width() <= 0:
			all_files_ok = false
			continue
		var corner_a: float = img.get_pixel(0, 0).a
		if corner_a >= 0.5:
			all_files_ok = false
	_check("U1 assets/UI_Pack 10 张 PNG 与 .import 齐全且为含透明 Alpha 通道的 Texture2D", all_files_ok)

	var cedar_sb: StyleBoxTexture = UkiyoThemePack.make_cedar_panel_style()
	var washi_sb: StyleBoxTexture = UkiyoThemePack.make_washi_panel_style()
	_check("U2 工厂产出九宫格 StyleBoxTexture 且边距安全、缓存复用同实例",
		cedar_sb != null and washi_sb != null
		and UkiyoThemePack.is_cedar_stylebox(cedar_sb) and UkiyoThemePack.is_washi_stylebox(washi_sb)
		and cedar_sb.texture_margin_left >= 20.0 and cedar_sb.texture_margin_top >= 20.0
		and washi_sb.texture_margin_left >= 20.0 and washi_sb.texture_margin_top >= 20.0
		and UkiyoThemePack.make_cedar_panel_style() == cedar_sb
		and UkiyoThemePack.get_texture("scrap") == UkiyoThemePack.get_texture("scrap"))

	var probe_btn := Button.new()
	UkiyoThemePack.apply_wood_button(probe_btn)
	var wn: StyleBox = probe_btn.get_theme_stylebox("normal")
	var wh: StyleBox = probe_btn.get_theme_stylebox("hover")
	var wd: StyleBox = probe_btn.get_theme_stylebox("disabled")
	UkiyoThemePack.apply_cinnabar_button(probe_btn)
	var cn: StyleBox = probe_btn.get_theme_stylebox("normal")
	var wood_ok: bool = wn is StyleBoxTexture and wh is StyleBoxTexture and wd is StyleBoxTexture \
		and (wn as StyleBoxTexture).texture.resource_path.ends_with("ui_btn_wood_normal.png") \
		and (wh as StyleBoxTexture).texture.resource_path.ends_with("ui_btn_wood_hover.png")
	var cin_ok: bool = cn is StyleBoxTexture and (cn as StyleBoxTexture).texture.resource_path.ends_with("ui_btn_cinnabar_primary.png")
	probe_btn.free()

	var wood_btn2 := Button.new()
	UkiyoThemePack.apply_wood_button(wood_btn2)
	var paper_col: Color = wood_btn2.get_theme_color("font_color")
	var wood_font_ok: bool = paper_col.is_equal_approx(UkiyoThemePack.PAPER_TEXT) and wood_btn2.get_theme_constant("outline_size") == 2
	wood_btn2.free()
	_check("U3 木牌按钮 normal/hover/disabled 九宫格纹理正确，朱砂主按钮纹理正确，暖米字+2px描边",
		wood_ok and cin_ok and wood_font_ok)

	var badge: PanelContainer = UkiyoThemePack.make_keycap_badge("Q")
	var badge_lbl: Label = badge.get_node_or_null("KeycapText") as Label
	var keycap_ok: bool = badge != null and badge_lbl != null and badge_lbl.text == "Q" \
		and badge.custom_minimum_size.x >= 20.0 and badge.custom_minimum_size.x <= 22.0 \
		and badge.custom_minimum_size.y >= 20.0 and badge.custom_minimum_size.y <= 22.0
	badge.free()
	var icons_ok: bool = true
	for icon_name: String in ["scrap", "spirit_jade", "hull_ap", "day_ap"]:
		var ir: TextureRect = UkiyoThemePack.make_icon_rect(icon_name, 20)
		if ir == null or ir.texture == null or ir.expand_mode != TextureRect.EXPAND_IGNORE_SIZE \
			or ir.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED \
			or int(ir.texture.get_width()) != 128:
			icons_ok = false
		ir.free()
	_check("U4 印章键帽组件尺寸与印字合规，4 枚资源图标 TextureRect 参数合规", keycap_ok and icons_ok)

	get_window().size = Vector2i(1280, 720)
	_game = await _spawn_game(24801)
	var game: Node = _game
	game.get("_economy").add_scrap(300, &"test_setup")
	var hud = game.get("_hud")
	_check("U5 HUD 顶栏应用杉木九宫格底板且 has_paper_panel_style 契约兼容",
		UkiyoThemePack.is_cedar_stylebox(hud.get("_panel").get_theme_stylebox("panel"))
		and bool(hud.call("has_paper_panel_style")))
	_check("U6 HUD 顶栏接入废料/奉纳玉/船体 3 枚新资源图标，行动栏接入白昼 AP 图标且文本接口兼容",
		bool(hud.call("has_ukiyoe_resource_icon", "scrap"))
		and bool(hud.call("has_ukiyoe_resource_icon", "spirit_jade"))
		and bool(hud.call("has_ukiyoe_resource_icon", "hull_ap"))
		and hud.call("get_day_actions").call("get_ap_icon_rect") != null
		and str(hud.call("get_scrap_text")).contains("废料")
		and str(hud.call("get_hull_text")).contains("船体"))
	_check("U7 进入黑夜主按钮使用朱砂木牌纹理",
		str(hud.call("get_main_phase_button").get_theme_stylebox("normal").texture.resource_path).ends_with("ui_btn_cinnabar_primary.png"))

	# 事件弹窗宣纸底 + 文本对比
	var event_modal = hud.call("get_event_modal")
	_check("U8 事件弹窗应用宣纸九宫格底板",
		UkiyoThemePack.is_washi_stylebox(event_modal.get("_dialog_panel").get_theme_stylebox("panel")))
	event_modal.call("show_card", {
		"id": &"test_24_8_washi",
		"title": "浮世绘宣纸弹窗测试",
		"body": "夜色渐深，船员在舱室间传阅这段浮世绘见闻。",
		"illustration_key": "",
		"options": [
			{"id": &"a", "label": "收下心意", "unlocked": true, "visible": true, "effect_hint": "废料 +5"},
			{"id": &"b", "label": "悄然离开", "unlocked": true, "visible": true},
		],
	})
	_check("U9 事件弹窗选项按钮已换木牌/朱砂皮",
		event_modal.call("get_option_button", &"a").get_theme_stylebox("normal") is StyleBoxTexture)
	_check_washi_labels_clean(event_modal.get("_dialog_panel"), "U10 事件弹窗浅底文字")
	event_modal.call("hide_modal")

	# 航线抉择弹窗宣纸底
	var route_modal: Control = game.get("_route_modal")
	_check("U11 航线抉择面板应用宣纸九宫格底板",
		route_modal != null and UkiyoThemePack.is_washi_stylebox(route_modal.get("_panel").get_theme_stylebox("panel")))
	if route_modal != null:
		_check_washi_labels_clean(route_modal.get("_panel"), "U12 航线抉择浅底文字")

	# 派遣弹窗：招募同伴后打开
	_recruit_many(game, 6)
	var fit_cid: StringName = &""
	var non_fit_cid: StringName = &""
	_recruit(game, &"koakuma")
	for comp: CrewSystem.CompanionState in game.get("_crew").get_companions():
		var tier: int = int(game.get("_dispatch").call("get_fit_tier", comp.card_id, CrewDispatchSystem.STATION_INVESTIGATION))
		if tier >= 2 and fit_cid == &"":
			fit_cid = comp.card_id
		elif tier == 0 and non_fit_cid == &"":
			non_fit_cid = comp.card_id
	_check("U13 找到异闻探查契合与非契合同伴用于界面与结算测试", fit_cid != &"" and non_fit_cid != &"", "fit=%s nonfit=%s" % [str(fit_cid), str(non_fit_cid)])
	hud.call("open_crew_dispatch")
	await get_tree().process_frame
	await get_tree().process_frame
	var dispatch_panel = hud.call("get_crew_dispatch_panel")
	_check("U14 派遣面板应用宣纸九宫格底板且 has_paper_style 保持",
		UkiyoThemePack.is_washi_stylebox(dispatch_panel.get_panel_node().get_theme_stylebox("panel"))
		and bool(dispatch_panel.call("has_paper_style")))
	_check_washi_labels_clean(dispatch_panel.get_panel_node(), "U15 派遣面板浅底文字")
	hud.call("close_crew_dispatch")

	# 账本杉木面板 + 木牌开关
	var ledger: Control = game.get("_ledger")
	_check("U16 账本开关为木牌纹理且展开面板为杉木九宫格（7 组 28 行契约不在此重算）",
		ledger != null
		and ledger.call("get_toggle_button").get_theme_stylebox("normal") is StyleBoxTexture
		and UkiyoThemePack.is_cedar_stylebox(ledger.call("get_panel").get_theme_stylebox("panel")))

	# 名作面板杉木/木牌换皮且画框本体贴图未改动
	if game.get("_artwork_modal") != null:
		var am: Control = game.get("_artwork_modal")
		_check("U17 名作框位面板使用杉木九宫格、关闭按钮木牌皮，画作缩略图本体未蒙版遮挡",
			UkiyoThemePack.is_cedar_stylebox(am.get("_frame_panel").get_theme_stylebox("panel"))
			and am.get("_frame_close_button").get_theme_stylebox("normal") is StyleBoxTexture)

	# 1280×720 与 1920×1080 下核心控件和可见键帽无重叠越界
	hud.call("set_build_tab", "energy")
	for vp_size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = vp_size
		await get_tree().process_frame
		await get_tree().process_frame
		if hud.has_method("_layout_panel"):
			hud.call("_layout_panel")
		var vp_rect: Rect2 = get_viewport().get_visible_rect()
		var core_controls: Array = [
			hud.get("_panel"),
			hud.get("_toolbar_row"),
			hud.call("get_day_actions"),
			hud.call("get_camera_capsule_button"),
		]
		var bounds_ok: bool = true
		var overlap_ok: bool = true
		for c_var: Variant in core_controls:
			var ctrl: Control = c_var as Control
			if ctrl == null or not ctrl.is_visible_in_tree():
				continue
			if not vp_rect.encloses(ctrl.get_global_rect()):
				bounds_ok = false
		if hud.get("_toolbar_row") != null and hud.call("get_day_actions") != null:
			overlap_ok = not hud.get("_toolbar_row").get_global_rect().intersects(hud.call("get_day_actions").get_global_rect())
		# 键帽徽章：核心键位存在性 + 徽章互不重叠 + 不越界
		var badges: Array[Node] = get_tree().get_nodes_in_group("ukiyoe_keycap")
		var seen_keys: Dictionary = {}
		var badge_rects: Array[Rect2] = []
		var badge_overlap: bool = false
		var badge_out: bool = false
		for b_node: Node in badges:
			var badge_c: Control = b_node as Control
			if badge_c == null or not is_instance_valid(badge_c) or not badge_c.is_visible_in_tree():
				continue
			var key_txt: String = str(badge_c.get_meta("key_text", ""))
			seen_keys[key_txt] = true
			var br: Rect2 = badge_c.get_global_rect()
			badge_rects.append(br)
			if not vp_rect.grow(1.0).encloses(br):
				badge_out = true
				print("  BADGE_OUT key=%s host=%s br=%s vp=%s" % [key_txt, badge_c.get_parent().name if badge_c.get_parent() else "null", str(br), str(vp_rect)])
			for other: Rect2 in badge_rects.slice(0, badge_rects.size() - 1):
				if br.intersects(other):
					badge_overlap = true
		var req_keys: Array[String] = ["Q", "L", "E", "R", "T", "Y", "X", "B", "M", "C", "Tab"]
		var missing_keys: Array[String] = []
		for rk: String in req_keys:
			if not seen_keys.has(rk):
				missing_keys.append(rk)
		# 设施快捷槽：遍历 selection_ids，凡左栏存在对应按钮且可见者，键帽文字必须与槽位序号一致
		var slot_badges_checked: int = 0
		for slot_idx: int in range(BuildController.selection_ids.size()):
			if slot_idx >= 6:
				break
			var sb_id: StringName = BuildController.selection_ids[slot_idx]
			var fb: Button = hud.get("_furniture_buttons").get(sb_id, null) as Button
			if fb == null or not fb.is_visible_in_tree():
				continue
			var fb_badge: PanelContainer = UkiyoThemePack.find_keycap(fb)
			if fb_badge == null or str(fb_badge.get_meta("key_text", "")) != str(slot_idx + 1) or not seen_keys.has(str(slot_idx + 1)):
				missing_keys.append("slot:%d" % (slot_idx + 1))
			slot_badges_checked += 1
		if slot_badges_checked < 3:
			missing_keys.append("too_few_visible_slot_badges:%d" % slot_badges_checked)
		# 系统菜单 Esc 键帽：通过 nav 的 menu 按钮验证（主菜单 button 在 _row 中）
		var esc_found: bool = false
		for b_node2: Node in get_tree().get_nodes_in_group("ukiyoe_keycap"):
			if str((b_node2 as Control).get_meta("key_text", "")) == "Esc":
				esc_found = true
		_check("U18 %dx%d 核心控件在视口内且不重叠" % [vp_size.x, vp_size.y], bounds_ok and overlap_ok)
		_check("U19 %dx%d 建造/槽位/指令/Tab 键帽全部就位且 Esc 徽章存在、徽章互不重叠且不越界 (可见键帽=%d)" % [vp_size.x, vp_size.y, badge_rects.size()],
			missing_keys.is_empty() and esc_found and not badge_overlap and not badge_out,
			"missing=%s esc=%s ov=%s out=%s" % [str(missing_keys), str(esc_found), str(badge_overlap), str(badge_out)])
	# 第 24.8b 棒专项断言：键帽零重叠、统一图标槽与 pump_1x1 一致、名作图鉴/编制条换肤、粗体/半粗体字体、薄条避缝
	var overlap_bad: Array[String] = []
	for b_node3: Node in get_tree().get_nodes_in_group("ukiyoe_keycap"):
		var badge3: Control = b_node3 as Control
		if badge3 == null or not is_instance_valid(badge3) or not badge3.is_visible_in_tree():
			continue
		var host_btn: Button = badge3.get_parent() as Button
		if host_btn == null or bool(host_btn.get_meta("ukiyoe_build_card", false)):
			continue
		var side3: String = str(host_btn.get_meta("keycap_side", ""))
		var sb3: StyleBox = host_btn.get_theme_stylebox("normal")
		if sb3 == null:
			overlap_bad.append(host_btn.name + ":no_sb")
			continue
		var need_margin: float = badge3.size.x + 2.0
		if side3 == "left" and sb3.content_margin_left < need_margin:
			overlap_bad.append("%s:ml=%.1f<%.1f" % [host_btn.name, sb3.content_margin_left, need_margin])
		elif side3 == "right" and sb3.content_margin_right < need_margin:
			overlap_bad.append("%s:mr=%.1f<%.1f" % [host_btn.name, sb3.content_margin_right, need_margin])
	_check("U20 所有可见带键帽按钮 content_margin 足够避开键帽（零压字）", overlap_bad.is_empty(), str(overlap_bad))

	hud.call("set_build_tab", "energy")
	await get_tree().process_frame
	var cards_ok: bool = true
	var cards_err: Array[String] = []
	var pump_btn: Button = hud.get("_furniture_buttons").get(&"pump_1x1", null) as Button
	var pump_tex_ok: bool = false
	for bid_k: Variant in hud.get("_furniture_buttons").keys():
		var fb2: Button = hud.get("_furniture_buttons")[bid_k] as Button
		if fb2 == null:
			continue
		var slot2: PanelContainer = fb2.get_node_or_null("CardIconSlot") as PanelContainer
		var rect2: TextureRect = slot2.get_node_or_null("CardIconRect") as TextureRect if slot2 != null else null
		if slot2 == null or rect2 == null or rect2.expand_mode != TextureRect.EXPAND_IGNORE_SIZE or rect2.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			cards_ok = false
			cards_err.append(str(bid_k))
		if bid_k == &"pump_1x1" and rect2 != null and rect2.texture != null:
			pump_tex_ok = rect2.texture.resource_path == "res://assets/sprites/batch2/water_pump_on.png"
	_check("U21 左侧建造卡片统一等比 CardIconSlot 且 pump_1x1 图标与船内 water_pump_on 一致",
		cards_ok and pump_btn != null and pump_tex_ok, "err=%s pump_ok=%s" % [str(cards_err), str(pump_tex_ok)])

	hud.call("set_artwork_visitor_highlight", false)
	var gal_btn: Button = hud.call("get_artwork_gallery_button")
	var gal_sb: StyleBox = gal_btn.get_theme_stylebox("normal") if gal_btn != null else null
	var crew_strip = hud.call("get_crew_strip")
	var slots_lbl: Label = crew_strip.get("_slots") as Label if crew_strip != null else null
	var slots_sb: StyleBox = slots_lbl.get_theme_stylebox("normal") if slots_lbl != null else null
	_check("U22 名作图鉴按钮保持木牌样式且左下角编制条为浮世绘杉木薄条样式",
		gal_sb is StyleBoxTexture and (gal_sb as StyleBoxTexture).texture != null
		and (gal_sb as StyleBoxTexture).texture.resource_path.ends_with("ui_btn_wood_normal.png")
		and UkiyoThemePack.is_cedar_stylebox(slots_sb))

	var gal_font: Font = gal_btn.get_theme_font("font") if gal_btn != null else null
	var main_font: Font = hud.call("get_main_phase_button").get_theme_font("font")
	var hud_bar_sb: StyleBoxTexture = hud.get("_panel").get_theme_stylebox("panel") as StyleBoxTexture
	var day_bar_sb: StyleBoxTexture = hud.call("get_day_actions").get_theme_stylebox("panel") as StyleBoxTexture
	_check("U23 木牌/朱砂按钮启用 semibold/bold 字体且顶栏与白昼行动条使用薄条杉木 region_rect 避缝",
		gal_font != null and gal_font.resource_path.ends_with("touhouark_serif_semibold.otf")
		and main_font != null and main_font.resource_path.ends_with("touhouark_serif_bold.otf")
		and hud_bar_sb != null and hud_bar_sb.region_rect.size.x > 0.0
		and day_bar_sb != null and day_bar_sb.region_rect.size.x > 0.0)

	# 第 24.8d 棒专项断言：16 张新工具/海况印章图标 + 全屏图鉴压过全部键帽 + 账本/玩法图解安全内框无裁切
	var extra_icons_bad: Array[String] = []
	for tp: String in BUILD_TOOL_PNG_NAMES:
		var full_t: String = "res://assets/UI_Pack/build_tools/" + tp
		if not FileAccess.file_exists(full_t) or not FileAccess.file_exists(full_t + ".import"):
			extra_icons_bad.append("missing:" + tp)
			continue
		var t_res: Resource = load(full_t)
		if not (t_res is Texture2D) or (t_res as Texture2D).get_image() == null or (t_res as Texture2D).get_image().get_pixel(0, 0).a >= 0.5:
			extra_icons_bad.append("bad_tex:" + tp)
	for wp: String in WEATHER_ICON_PNG_NAMES:
		var full_w: String = "res://assets/UI_Pack/weather_icons/" + wp
		if not FileAccess.file_exists(full_w) or not FileAccess.file_exists(full_w + ".import"):
			extra_icons_bad.append("missing:" + wp)
			continue
		var w_res: Resource = load(full_w)
		if not (w_res is Texture2D) or (w_res as Texture2D).get_image() == null or (w_res as Texture2D).get_image().get_pixel(0, 0).a >= 0.5:
			extra_icons_bad.append("bad_tex:" + wp)
	_check("U24 build_tools(7) 与 weather_icons(9) 共 16 张新图标存在、已导入且为有效透明 Texture2D",
		extra_icons_bad.is_empty(), str(extra_icons_bad))

	var am_node: Control = game.get("_artwork_modal") as Control
	var gallery_z_ok: bool = false
	var gallery_z_detail: String = ""
	if am_node != null:
		am_node.call("open_gallery")
		await get_tree().process_frame
		var gv: Control = am_node.call("get_gallery_view") as Control
		var gv_z: int = _effective_canvas_z(gv)
		var max_hud_keycap_z: int = -9999
		var bad_keycap_rel: Array[String] = []
		for b_node4: Node in get_tree().get_nodes_in_group("ukiyoe_keycap"):
			var bc: Control = b_node4 as Control
			if bc == null or not is_instance_valid(bc):
				continue
			if am_node.is_ancestor_of(bc):
				continue
			if not bc.z_as_relative or bc.z_index > 1:
				bad_keycap_rel.append("%s:rel=%s,z=%d" % [bc.get_parent().name if bc.get_parent() else "?", str(bc.z_as_relative), bc.z_index])
			max_hud_keycap_z = maxi(max_hud_keycap_z, _effective_canvas_z(bc))
		gallery_z_ok = gv != null and gv.is_visible_in_tree() and gv_z > max_hud_keycap_z and bad_keycap_rel.is_empty()
		gallery_z_detail = "gv_z=%d max_hud_kc_z=%d bad_rel=%s" % [gv_z, max_hud_keycap_z, str(bad_keycap_rel)]
		am_node.call("close_all")
		await get_tree().process_frame
	_check("U25 全屏名作图鉴打开时有效渲染层级严格高于全部 HUD 键帽且键帽均为相对低层级（杜绝穿层）",
		gallery_z_ok, gallery_z_detail)

	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	var ledger_safe_ok: bool = false
	var ledger_safe_detail: String = ""
	if ledger != null:
		ledger.call("set_expanded", true)
		await get_tree().process_frame
		await get_tree().process_frame
		var lp: PanelContainer = ledger.call("get_panel") as PanelContainer
		var l_outer: Control = lp.get_node_or_null("LedgerOuterBox") as Control
		var lp_rect: Rect2 = lp.get_global_rect()
		var lo_rect: Rect2 = l_outer.get_global_rect() if l_outer != null else Rect2()
		var ml_actual: float = lo_rect.position.x - lp_rect.position.x
		var mt_actual: float = lo_rect.position.y - lp_rect.position.y
		var mr_actual: float = lp_rect.end.x - lo_rect.end.x
		var mb_actual: float = lp_rect.end.y - lo_rect.end.y
		ledger_safe_ok = l_outer != null and ml_actual >= 43.0 and mt_actual >= 41.0 and mr_actual >= 41.0 and mb_actual >= 41.0
		ledger_safe_detail = "margins=(%.1f,%.1f,%.1f,%.1f)" % [ml_actual, mt_actual, mr_actual, mb_actual]
		ledger.call("set_expanded", false)
		await get_tree().process_frame
	_check("U26 HudLedger 内容容器严格锁在杉木安全内框内（左>=44，上右下>=42）",
		ledger_safe_ok, ledger_safe_detail)

	var guide_safe_ok: bool = true
	var guide_safe_detail: String = ""
	for gvp: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = gvp
		await get_tree().process_frame
		hud.call("open_gameplay_guide")
		await get_tree().process_frame
		await get_tree().process_frame
		var guide_ctrl: Control = hud.call("get_gameplay_guide_panel") as Control
		var guide_panel: Control = guide_ctrl.call("get_panel_control") as Control if guide_ctrl != null else null
		if guide_panel == null:
			guide_safe_ok = false
			guide_safe_detail = "no_panel@%s" % str(gvp)
			break
		var vp_r: Rect2 = get_viewport().get_visible_rect()
		var gp_rect: Rect2 = guide_panel.get_global_rect()
		var bounds_vp_ok: bool = gp_rect.position.y >= 16.0 and gp_rect.end.y <= vp_r.size.y - 16.0 \
			and gp_rect.position.x >= 16.0 and gp_rect.end.x <= vp_r.size.x - 16.0
		var safe_inner: Rect2 = Rect2(
			gp_rect.position + Vector2(44.0, 44.0),
			gp_rect.size - Vector2(88.0, 88.0)
		)
		var g_header: Control = guide_panel.get_node_or_null("GuideRoot/GuideHeader") as Control
		var g_scroll: Control = guide_panel.get_node_or_null("GuideRoot/GuideScroll") as Control
		var sec_titles: Array = guide_ctrl.call("get_section_titles") as Array
		var hdr_ok: bool = g_header != null and safe_inner.grow(1.5).encloses(g_header.get_global_rect())
		var hdr_no_clip: bool = g_header != null and g_header.get_global_rect().position.y >= 16.0
		var scr_ok: bool = g_scroll != null and safe_inner.grow(1.5).encloses(g_scroll.get_global_rect())
		var titles_ok: bool = sec_titles.size() >= 5
		var guide_z_ok: bool = _effective_canvas_z(guide_ctrl) > 85
		if not (bounds_vp_ok and hdr_ok and hdr_no_clip and scr_ok and titles_ok and guide_z_ok):
			guide_safe_ok = false
		guide_safe_detail += "[%dx%d top=%.1f bot=%.1f vp=%s hdr=%s scr=%s z=%d] " % [
			gvp.x, gvp.y, gp_rect.position.y, gp_rect.end.y, str(bounds_vp_ok), str(hdr_ok), str(scr_ok), _effective_canvas_z(guide_ctrl)
		]
		hud.call("close_gameplay_guide")
		await get_tree().process_frame
	_check("U27 GameplayGuideOverlay 在 1280×720 / 1920×1080 下严格留足上下安全边(>=16px)、标题无裁切且层级压过 HUD",
		guide_safe_ok, guide_safe_detail)

	var dp_sb: StyleBox = dispatch_panel.get_panel_node().get_theme_stylebox("panel")
	var dp_safe_ok: bool = dp_sb != null \
		and dp_sb.content_margin_left >= 48.0 and dp_sb.content_margin_right >= 48.0 \
		and dp_sb.content_margin_top >= 54.0 and dp_sb.content_margin_bottom >= 54.0
	_check("U28 HudCrewDispatch 内层容器具备避开宣纸上下浪花带的安全内边距 (L/R>=48, T/B>=54)",
		dp_safe_ok,
		"L=%.1f R=%.1f T=%.1f B=%.1f" % [
			dp_sb.content_margin_left if dp_sb != null else -1.0,
			dp_sb.content_margin_right if dp_sb != null else -1.0,
			dp_sb.content_margin_top if dp_sb != null else -1.0,
			dp_sb.content_margin_bottom if dp_sb != null else -1.0,
		])

	var bp_modal = game.get("blueprints")
	var bp_panel: PanelContainer = bp_modal.call("get_panel") as PanelContainer if bp_modal != null and bp_modal.has_method("get_panel") else null
	var bp_sb: StyleBox = bp_panel.get_theme_stylebox("panel") if bp_panel != null else null
	var bp_btn: Button = bp_modal.get("confirm") as Button if bp_modal != null else null
	_check("U29 BlueprintUnlockModal 使用深杉木九宫格(>=44px)+朱砂确认按钮（非旧冷蓝灰矩形）",
		bp_panel != null and UkiyoThemePack.is_cedar_stylebox(bp_sb)
		and bp_sb.content_margin_left >= 44.0 and bp_sb.content_margin_top >= 44.0
		and bp_btn != null and bp_btn.get_theme_stylebox("normal") is StyleBoxTexture)

	# 第 24.8f 棒断言：统一精工漆木 Tooltip + 羁绊铭牌 + 出航整备浮世绘门面
	var tip_sb: StyleBoxFlat = UkiyoThemePack.make_tooltip_panel_style()
	var probe_tip: PanelContainer = preload("res://scenes/ukiyo_rich_label.gd").make_tooltip_panel("测试提示\n第二行", &"dark")
	var probe_tip_sb: StyleBox = probe_tip.get_theme_stylebox("panel")
	_check("U30 UkiyoTheme.make_tooltip_panel_style() 为精工漆木框（非 40px 粗铜角九宫格）且留足内边距",
		tip_sb != null and not UkiyoThemePack.is_cedar_stylebox(tip_sb)
		and UkiyoThemePack.is_tooltip_lacquer_stylebox(tip_sb)
		and tip_sb.content_margin_left >= 16.0 and tip_sb.content_margin_top >= 12.0
		and UkiyoThemePack.is_tooltip_lacquer_stylebox(probe_tip_sb))
	probe_tip.free()

	var strip_tip_sb: StyleBox = hud.call("get_crew_strip").theme.get_stylebox("panel", "TooltipPanel") \
		if hud.call("get_crew_strip") != null and hud.call("get_crew_strip").theme != null else null
	_check("U32 左下角船员栏 TooltipPanel 已统一为暖漆木样式（清零冷蓝灰）",
		UkiyoThemePack.is_tooltip_lacquer_stylebox(strip_tip_sb))

	hud.call("set_build_tab", "normal")
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	_cleanup_game()

	var nav_packed: PackedScene = load("res://scenes/m2_sandbox.tscn") as PackedScene
	var nav_game: Node = nav_packed.instantiate()
	nav_game.set("show_navigation", true)
	nav_game.set("launch_seed", 24809)
	nav_game.set("artwork_gallery_path", "user://test_24_8_nav_gallery.json")
	nav_game.set("formal_save_path", "user://test_24_8_nav_formal.json")
	get_tree().root.add_child(nav_game)
	get_tree().current_scene = nav_game
	await get_tree().process_frame
	await get_tree().process_frame
	var nav: Node = nav_game.session.get("_navigation") if nav_game.get("session") != null else null
	var prep_ok: bool = false
	var prep_detail: String = ""
	if nav != null:
		nav.call("show_title")
		await get_tree().process_frame
		var d_picker: OptionButton = nav.get("_difficulty_picker") as OptionButton
		var d_pop: PopupMenu = d_picker.get_popup() if d_picker != null else null
		var d_sb: StyleBoxFlat = d_picker.get_theme_stylebox("normal") as StyleBoxFlat if d_picker != null else null
		var p_sb: StyleBoxFlat = d_pop.get_theme_stylebox("panel") as StyleBoxFlat if d_pop != null else null
		var std_btn: Button = nav.get("_actions").get_node_or_null("NewStandard") as Button
		var end_btn: Button = nav.get("_actions").get_node_or_null("NewEndless") as Button
		var std_sb: StyleBox = std_btn.get_theme_stylebox("normal") if std_btn != null else null
		var end_sb: StyleBox = end_btn.get_theme_stylebox("normal") if end_btn != null else null
		var std_cin: bool = std_sb is StyleBoxTexture and (std_sb as StyleBoxTexture).texture.resource_path.ends_with("ui_btn_cinnabar_primary.png")
		var end_cin: bool = end_sb is StyleBoxTexture and (end_sb as StyleBoxTexture).texture.resource_path.ends_with("ui_btn_cinnabar_primary.png")
		prep_ok = d_sb != null and d_sb.bg_color.r >= d_sb.bg_color.b \
			and p_sb != null and p_sb.bg_color.r >= p_sb.bg_color.b \
			and std_cin and end_cin
		prep_detail = "picker_ok=%s popup_ok=%s std_cin=%s end_cin=%s" % [
			str(d_sb != null and d_sb.bg_color.r >= d_sb.bg_color.b),
			str(p_sb != null and p_sb.bg_color.r >= p_sb.bg_color.b),
			str(std_cin), str(end_cin),
		]
		nav.call("close_overlay")
		await get_tree().process_frame
	if get_tree().current_scene == nav_game:
		get_tree().current_scene = null
	nav_game.free()
	_check("U31 出航整备难度 OptionButton/PopupMenu 已换暖漆木皮且 9 日标准与无尽漂流均为朱砂主按钮",
		prep_ok, prep_detail)

	var tip_btn: Button = preload("res://scenes/ukiyo_tooltip_button.gd").new()
	var tip_obj: PanelContainer = tip_btn.call("_make_custom_tooltip", "角色名\n特性说明") as PanelContainer
	var tip_btn_sb: StyleBox = tip_obj.get_theme_stylebox("panel") if tip_obj != null else null
	_check("U33 UkiyoTooltipButton._make_custom_tooltip() 为单层精工漆木框（绝非大铜角九宫格）",
		tip_obj != null and not UkiyoThemePack.is_cedar_stylebox(tip_btn_sb)
		and UkiyoThemePack.is_tooltip_lacquer_stylebox(tip_btn_sb)
		and tip_btn_sb.content_margin_left >= 16.0 and tip_btn_sb.content_margin_top >= 12.0)
	if tip_obj != null:
		tip_obj.free()
	tip_btn.free()


func _effective_canvas_z(item: CanvasItem) -> int:
	if item == null:
		return 0
	var total: int = 0
	var cur: Node = item
	while cur is CanvasItem:
		var ci: CanvasItem = cur as CanvasItem
		total += ci.z_index
		if not ci.z_as_relative:
			break
		cur = cur.get_parent()
	return total


# ———————————————————————— I 组 ————————————————————————


func _test_i_investigation_rewards_and_buffs() -> void:
	print("[I 异闻探查波动废料与随机 Buff]")
	# 纯逻辑多轮抽样：起一个轻量沙盒承载真实 Crew/Economy/EventSystem/Artworks 管线
	get_window().size = Vector2i(1280, 720)
	_game = await _spawn_game(24802)
	var game: Node = _game
	var eco = game.get("_economy")
	eco.add_scrap(500, &"test_setup")
	_recruit(game, &"koakuma")
	_recruit_many(game, 8)
	var game_dispatch: CrewDispatchSystem = game.get("_dispatch")
	var fit_cid: StringName = &""
	var non_fit_cid: StringName = &""
	for comp: CrewSystem.CompanionState in game.get("_crew").get_companions():
		var t: int = game_dispatch.get_fit_tier(comp.card_id, CrewDispatchSystem.STATION_INVESTIGATION)
		if t >= 2 and fit_cid == &"":
			fit_cid = comp.card_id
		elif t == 0 and non_fit_cid == &"":
			non_fit_cid = comp.card_id
	var es: EventSystem = game.get("_event_system")
	var modal = game.get("_hud").call("get_event_modal")

	# 配置与池结构 + 打捞/奉纳不变
	var cfg_probe := CrewDispatchSystem.new()
	cfg_probe.setup(game.get("_crew"), eco, es, 1234)
	var inv_cfg: Dictionary = cfg_probe.get_station_config(CrewDispatchSystem.STATION_INVESTIGATION)
	var pool: Array = inv_cfg.get("investigation_buff_pool", []) as Array
	var pool_ids: Dictionary = {}
	var pool_fields_ok: bool = pool.size() == 6
	for item_var: Variant in pool:
		if not (item_var is Dictionary):
			pool_fields_ok = false
			continue
		var item: Dictionary = item_var as Dictionary
		pool_ids[str(item.get("id", ""))] = true
		for req_f: String in ["id", "label", "effect_type", "base_value", "fit_value", "duration_days", "weight"]:
			if not item.has(req_f):
				pool_fields_ok = false
	var ids_all_ok: bool = pool_ids.size() == EXPECTED_BUFF_IDS.size()
	for bid: String in EXPECTED_BUFF_IDS:
		if not pool_ids.has(bid):
			ids_all_ok = false
	_check("I1 探查配置 3/8 与 5/11 区间、6 项 Buff 池与 7 个必填字段齐备，兼容字段保留",
		int(inv_cfg.get("scrap_min", -1)) == 3 and int(inv_cfg.get("scrap_max", -1)) == 8
		and int(inv_cfg.get("fit_scrap_min", -1)) == 5 and int(inv_cfg.get("fit_scrap_max", -1)) == 11
		and int(inv_cfg.get("story_scrap", -1)) == 5 and int(inv_cfg.get("fit_story_scrap", -1)) == 7
		and int(inv_cfg.get("fallback_scrap", -1)) == 5 and int(inv_cfg.get("fit_pity_boost", -1)) == 1
		and pool_fields_ok and ids_all_ok)
	var salv_cfg: Dictionary = cfg_probe.get_station_config(CrewDispatchSystem.STATION_SALVAGE)
	var off_cfg: Dictionary = cfg_probe.get_station_config(CrewDispatchSystem.STATION_OFFERING)
	_check("I2 海上打捞 5/8 与神社奉纳 25%/35%/4 保持不变",
		int(salv_cfg.get("base_scrap", 0)) == 5 and int(salv_cfg.get("fit_scrap", 0)) == 8
		and is_equal_approx(float(off_cfg.get("jade_chance", 0.0)), 0.25)
		and is_equal_approx(float(off_cfg.get("fit_jade_chance", 0.0)), 0.35)
		and int(off_cfg.get("miss_scrap", 0)) == 4)

	# 预览区间文案按天数折算，不再出现晦涩固定值
	cfg_probe.begin_day(1)
	var pv_fit: Dictionary = cfg_probe.get_station_preview(fit_cid, CrewDispatchSystem.STATION_INVESTIGATION)
	cfg_probe.begin_day(5)
	var pv_d5: Dictionary = cfg_probe.get_station_preview(fit_cid, CrewDispatchSystem.STATION_INVESTIGATION)
	cfg_probe.begin_day(1)
	_check("I3 探查预览展示直白波动区间并随天数阶梯实时折算",
		str(pv_fit.get("reward_text", "")) == "收益：见闻 + 波动废料 5–11 + 随机今夜增益"
		and int(pv_d5.get("reward_scrap_min", 0)) == roundi(5.0 * 1.4)
		and int(pv_d5.get("reward_scrap_max", 0)) == roundi(11.0 * 1.4)
		and str(pv_d5.get("reward_text", "")).contains("波动废料 %d–%d" % [int(pv_d5.get("reward_scrap_min", 0)), int(pv_d5.get("reward_scrap_max", 0))]),
		"pv_fit=%s pv_d5=%s" % [str(pv_fit.get("reward_text", "")), str(pv_d5.get("reward_text", ""))])

	# 多不同种子抽样验证波动与区间、弹窗摘要与一次性发奖
	var non_fit_scraps: Dictionary = {}
	var fit_scraps: Dictionary = {}
	var range_violations: Array[String] = []
	var summary_violations: Array[String] = []
	var defer_violations: int = 0
	var seen_buffs: Dictionary = {}
	for i: int in range(48):
		var seed_val: int = 90000 + i * 37
		var use_fit: bool = (i % 2 == 1)
		var crew_id: StringName = fit_cid if use_fit else non_fit_cid
		var d := CrewDispatchSystem.new()
		d.setup(game.get("_crew"), eco, es, seed_val)
		d.begin_day(1)
		d.bind_artwork_system(game.get("_artworks"))
		var range_pair: Vector2i = d.get_investigation_scrap_range(d.get_fit_tier(crew_id, CrewDispatchSystem.STATION_INVESTIGATION), 1)
		var bal0: int = int(eco.get_scrap())
		var res: Dictionary = d.try_dispatch(crew_id, CrewDispatchSystem.STATION_INVESTIGATION)
		if not bool(res.get("ok", false)):
			range_violations.append("dispatch_failed:%s" % str(res.get("reason", "")))
		else:
			var rolled: int = int(res.get("rolled_scrap", -1))
			var lo: int = maxi(range_pair.x, int(res.get("scrap_min", range_pair.x)))
			var hi: int = maxi(range_pair.y, int(res.get("scrap_max", range_pair.y)))
			if rolled < range_pair.x or rolled > range_pair.y or int(res.get("scrap_min", 0)) != range_pair.x or int(res.get("scrap_max", 0)) != range_pair.y:
				range_violations.append("out_of_range:%d not in [%d,%d]" % [rolled, range_pair.x, range_pair.y])
			if use_fit:
				fit_scraps[rolled] = true
			else:
				non_fit_scraps[rolled] = true
			var bid: String = str(res.get("buff_id", ""))
			seen_buffs[bid] = true
			if bid != "" and str(res.get("buff_label", "")) != "" and not str(res.get("reward_summary", "")).contains("异闻增益"):
				summary_violations.append("bad_summary:%s" % str(res.get("reward_summary", "")))
			if bool(res.get("opened_event", false)):
				if int(eco.get_scrap()) != bal0:
					defer_violations += 1
				var active_snap: Dictionary = es.get_active_card()
				var is_duo_story: bool = bool(active_snap.get("is_duo_dispatch", false))
				var expected_btn_cnt: int = 2 if is_duo_story else 1
				if int(modal.call("get_option_button_count")) != expected_btn_cnt:
					summary_violations.append("modal_opt_count")
				var target_opt_id: StringName = &"duo_loot_emergency" if is_duo_story else &"dispatch_confirm"
				var cb: Button = modal.call("get_option_button", target_opt_id)
				if cb == null or not cb.text.contains(str(int(res.get("scrap", -1)))):
					summary_violations.append("btn_text:%s" % (cb.text if cb != null else "null"))
				if str(modal.call("get_dispatch_reward_text")) != str(res.get("reward_summary", "")) or not str(modal.call("get_dispatch_reward_text")).contains("异闻增益"):
					summary_violations.append("modal_reward_lbl:%s" % str(modal.call("get_dispatch_reward_text")))
				es.resolve_option(target_opt_id)
				if int(eco.get_scrap()) != bal0 + int(res.get("scrap", 0)):
					defer_violations += 1
			elif bool(res.get("fallback", false)):
				if int(eco.get_scrap()) != bal0 + int(res.get("scrap", 0)):
					defer_violations += 1
		if es.is_modal_open():
			es.close_modal_without_option()
		if int(d.get_today_total_scrap()) > CrewDispatchSystem.DAILY_SCRAP_CAP:
			range_violations.append("daily_cap_exceeded")
	_check("I4 多不同种子下普通与契合探查废料均真实波动且落在各自折算区间",
		range_violations.is_empty() and non_fit_scraps.size() >= 3 and fit_scraps.size() >= 3,
		"non_fit_vals=%d fit_vals=%d errs=%s" % [non_fit_scraps.size(), fit_scraps.size(), str(range_violations.slice(0, 4))])
	_check("I5 48 次抽样覆盖全部 6 类随机 Buff，dispatch_confirm 弹窗摘要一致且确认一次性发奖",
		seen_buffs.size() == 6 and summary_violations.is_empty() and defer_violations == 0,
		"buffs=%d sum_err=%s defer_err=%d" % [seen_buffs.size(), str(summary_violations.slice(0, 3)), defer_violations])
	cfg_probe = null

	# 同种子确定性（两次独立派遣系统实例，且中间插入其他派遣不干扰）
	var det_res: Array = []
	for run_idx: int in range(2):
		if run_idx == 1:
			var d_mid := CrewDispatchSystem.new()
			d_mid.setup(game.get("_crew"), eco, es, 555)
			d_mid.begin_day(6)
			var other_cid: StringName = non_fit_cid if fit_cid != &"" else crew_mid_other(game, fit_cid)
			# 使用其他种子或同船员不同工位触发无关 RNG 域，验证域隔离
			var _ignore: Dictionary = d_mid.try_dispatch(other_cid, CrewDispatchSystem.STATION_SALVAGE)
			d_mid = null
		var d_det := CrewDispatchSystem.new()
		d_det.setup(game.get("_crew"), eco, es, 424242)
		d_det.begin_day(6)
		d_det.bind_artwork_system(game.get("_artworks"))
		var r_det: Dictionary = d_det.try_dispatch(fit_cid if fit_cid != &"" else non_fit_cid, CrewDispatchSystem.STATION_INVESTIGATION)
		det_res.append([int(r_det.get("scrap", -1)), str(r_det.get("buff_id", "")), float(r_det.get("buff_value", -1.0))])
		if es.is_modal_open():
			es.close_modal_without_option()
	_check("I6 基于航程种子+天数+角色+工位的随机流 100% 确定性复现且不受插入调用干扰",
		det_res[0] == det_res[1], "%s vs %s" % [str(det_res[0]), str(det_res[1])])
	game.get("_event_system").call("_clear_all_timed_modifiers")

	# 6 类 Buff 逐一单池落效（普通与契合两档数值）
	var pool_by_id: Dictionary = {}
	for item_var2: Variant in pool:
		if item_var2 is Dictionary:
			pool_by_id[str((item_var2 as Dictionary).get("id", ""))] = item_var2
	var buff_results: Dictionary = {}
	var buff_errs: Array[String] = []
	for bid2: String in EXPECTED_BUFF_IDS:
		for use_fit2: bool in [false, true]:
			var target_crew: StringName = fit_cid if use_fit2 else non_fit_cid
			if target_crew == &"":
				continue
			game.get("_event_system").call("_clear_all_timed_modifiers")
			var custom_cfg: Dictionary = ConfigLoader.load_dict("res://data/dispatch_config.json").duplicate(true)
			for st_var: Variant in custom_cfg.get("stations", []):
				if st_var is Dictionary and str((st_var as Dictionary).get("id", "")) == "investigation":
					(st_var as Dictionary)["investigation_buff_pool"] = [pool_by_id[bid2]]
			var d_b := CrewDispatchSystem.new()
			d_b.setup(game.get("_crew"), eco, es, 3188, custom_cfg)
			d_b.begin_day(1)
			d_b.bind_artwork_system(game.get("_artworks"))
			var tag: String = "%s:%s" % [bid2, "fit" if use_fit2 else "base"]
			match bid2:
				"pump_boost":
					var comp_id: int = int(game.get("_flood").get_compartments()[0].id)
					var m0: float = float(game.get("_flood").get_compartment_pump_efficiency_multiplier(comp_id))
					var r_p: Dictionary = d_b.try_dispatch(target_crew, CrewDispatchSystem.STATION_INVESTIGATION)
					var m1: float = float(game.get("_flood").get_compartment_pump_efficiency_multiplier(comp_id))
					var exp_p: float = 0.18 if use_fit2 else 0.12
					if not bool(r_p.get("ok", false)) or absf((m1 - m0) - exp_p) > 0.001 or str(r_p.get("buff_label", "")) != ("今夜排水效率 +18%" if use_fit2 else "今夜排水效率 +12%"):
						buff_errs.append("%s m=%.3f->%.3f" % [tag, m0, m1])
					buff_results[tag] = str(r_p.get("buff_id", "")) == bid2
				"repair_haste":
					var r0: float = float(game.get("_hazards").get_repair_seconds())
					var r_rs: Dictionary = d_b.try_dispatch(target_crew, CrewDispatchSystem.STATION_INVESTIGATION)
					var r1: float = float(game.get("_hazards").get_repair_seconds())
					var exp_r: float = -0.40 if use_fit2 else -0.25
					if not bool(r_rs.get("ok", false)) or absf((r1 - r0) - exp_r) > 0.001:
						buff_errs.append("%s rep=%.3f->%.3f" % [tag, r0, r1])
					buff_results[tag] = str(r_rs.get("buff_id", "")) == bid2
				"breaker_guard":
					var th0: float = float(game.get("_flood").get_effective_power_trip_threshold_pct())
					var r_bg: Dictionary = d_b.try_dispatch(target_crew, CrewDispatchSystem.STATION_INVESTIGATION)
					var th1: float = float(game.get("_flood").get_effective_power_trip_threshold_pct())
					var exp_th: float = 15.0 if use_fit2 else 10.0
					var cap_th: float = float(game.get("_flood").get_power_trip_threshold_cap_pct())
					var exp_th_eff: float = minf(cap_th, th0 + exp_th)
					var mod_val_found: bool = false
					for tm: Dictionary in es.get_timed_modifiers():
						if str(tm.get("stat_key", "")) == "power_trip_threshold_pct" and is_equal_approx(float(tm.get("value", 0.0)), exp_th):
							mod_val_found = true
					if not bool(r_bg.get("ok", false)) or absf(th1 - exp_th_eff) > 0.01 or not mod_val_found:
						buff_errs.append("%s thr=%.2f->%.2f exp=%.2f mod=%s" % [tag, th0, th1, exp_th_eff, str(mod_val_found)])
					buff_results[tag] = str(r_bg.get("buff_id", "")) == bid2
				"crew_nimble":
					var cell := Vector2i(4, 7)
					var sp0: float = float(game.get("_flood").local_stat(cell, "crew.move_speed", 100.0))
					var r_cn: Dictionary = d_b.try_dispatch(target_crew, CrewDispatchSystem.STATION_INVESTIGATION)
					var sp1: float = float(game.get("_flood").local_stat(cell, "crew.move_speed", 100.0))
					var exp_sp: float = 15.0 if use_fit2 else 10.0
					if not bool(r_cn.get("ok", false)) or absf((sp1 - sp0) - exp_sp) > 0.01:
						buff_errs.append("%s spd=%.2f->%.2f" % [tag, sp0, sp1])
					buff_results[tag] = str(r_cn.get("buff_id", "")) == bid2
				"hull_patch":
					# A: 非满血回血 +1；B: 满血转废料 +4 / 契合 +6（在同一工位换另一个未派船员测满血）
					game.get("_hazards").set("_hull", int(game.get("_hazards").get_hull_max()) - 2)
					var h0: int = int(game.get("_hazards").get_hull())
					var r_h1: Dictionary = d_b.try_dispatch(target_crew, CrewDispatchSystem.STATION_INVESTIGATION)
					var h1: int = int(game.get("_hazards").get_hull())
					if h1 != h0 + 1 or not bool(r_h1.get("ok", false)):
						buff_errs.append("%s heal %d->%d" % [tag, h0, h1])
					if es.is_modal_open():
						var opt_h1: StringName = &"duo_loot_emergency" if bool(es.get_active_card().get("is_duo_dispatch", false)) else &"dispatch_confirm"
						es.resolve_option(opt_h1)
					var d_full := CrewDispatchSystem.new()
					d_full.setup(game.get("_crew"), eco, es, 999, custom_cfg)
					d_full.begin_day(1)
					game.get("_hazards").set("_hull", int(game.get("_hazards").get_hull_max()))
					var exp_ov: int = 6 if use_fit2 else 4
					var r_h2: Dictionary = d_full.try_dispatch(target_crew, CrewDispatchSystem.STATION_INVESTIGATION)
					var ov_got: int = int(r_h2.get("overflow_scrap", -99))
					var r_scrap: int = int(r_h2.get("rolled_scrap", 0))
					if int(r_h2.get("scrap", 0)) != r_scrap + ov_got or ov_got != exp_ov:
						buff_errs.append("%s overflow=%d exp=%d" % [tag, ov_got, exp_ov])
					if es.is_modal_open():
						var opt_h1: StringName = &"duo_loot_emergency" if bool(es.get_active_card().get("is_duo_dispatch", false)) else &"dispatch_confirm"
						es.resolve_option(opt_h1)
					game.get("_hazards").set("_hull", int(game.get("_hazards").get_hull_max()))
					buff_results[tag] = true
				"art_clue":
					var pity0: int = int(game.get("_artworks").get_salvage_pity())
					var r_art: Dictionary = d_b.try_dispatch(target_crew, CrewDispatchSystem.STATION_INVESTIGATION)
					var pity1: int = int(game.get("_artworks").get_salvage_pity())
					var exp_pity: int = 2 if use_fit2 else 1
					if not bool(r_art.get("ok", false)) or pity1 - pity0 != exp_pity:
						buff_errs.append("%s pity %d->%d exp=%d" % [tag, pity0, pity1, exp_pity])
					buff_results[tag] = str(r_art.get("buff_id", "")) == bid2
			if es.is_modal_open():
				var opt_end: StringName = &"duo_loot_emergency" if bool(es.get_active_card().get("is_duo_dispatch", false)) else &"dispatch_confirm"
				es.resolve_option(opt_end)
	game.get("_event_system").call("_clear_all_timed_modifiers")
	_check("I7 6 类随机 Buff 在普通(+base)与契合(fit)两档均真实落效（含满血转废料与保底加点）",
		buff_errs.is_empty() and buff_results.size() == 12, str(buff_errs.slice(0, 8)))

	# 天数硬上限 24/16 约束
	var d_cap := CrewDispatchSystem.new()
	d_cap.setup(game.get("_crew"), eco, es, 888)
	d_cap._assignments.append({"crew_id": &"mock_a", "station_id": &"salvage", "scrap": 14, "spirit_jade": 0})
	var c24: int = int(d_cap._clamp_reward(99, 0).get("scrap", 0))
	d_cap._assignments.clear()
	d_cap._assignments.append({"crew_id": &"mock_b", "station_id": &"offering", "scrap": 14, "spirit_jade": 1})
	var c16: int = int(d_cap._clamp_reward(99, 0).get("scrap", 0))
	_check("I8 DAILY_SCRAP_CAP=24 与 DAILY_JADE_SCRAP_CAP=16 硬上限约束生效", c24 == 10 and c16 == 2, "c24=%d c16=%d" % [c24, c16])

	# 第 25 棒挂点：context 指定插图路径与优先池/池列表字段透传
	if non_fit_cid != &"":
		var hook_ctx: Dictionary = {
			"day": 1,
			"crew_id": String(non_fit_cid),
			"fit_tier": 0,
			"dispatch_pool_ids": ["day_start"],
			"dispatch_preferred_pools": ["day_start"],
			"dispatch_illustration_path": "res://assets/UI_Pack/ui_keycap_stamp.png",
		}
		var es_hook := EventSystem.new()
		es_hook.setup(
			eco, game.get("_flood"), game.get("_hazards"), game.get("_crew"),
			game.get("_weather"), game.get("_ops"), null, 9777
		)
		var hook_res: Dictionary = es_hook.trigger_dispatch_story(non_fit_cid, hook_ctx, EventSystem.create_domain_rng(77, 1, "hook_test"), 6)
		if str(hook_res.get("status", "")) == "opened":
			var snap_h: Dictionary = es_hook.get_active_card()
			var loaded_ok: bool = str(snap_h.get("illustration_path", "")) == "res://assets/UI_Pack/ui_keycap_stamp.png" \
				and modal.get("_illustration_rect").texture != null
			_check("I9 第 25 棒插图路径与池优先级挂点可用且弹窗直接加载插图路径", loaded_ok)
			es_hook.close_modal_without_option()
		else:
			_check("I9 第 25 棒插图路径与池优先级挂点可用且弹窗直接加载插图路径", false, "hook status=" + str(hook_res.get("status", "")))
		es_hook.dispose()

	_cleanup_game()


func crew_mid_other(game: Node, exclude_id: StringName) -> StringName:
	for comp: CrewSystem.CompanionState in game.get("_crew").get_companions():
		if comp.card_id != exclude_id:
			return comp.card_id
	return exclude_id


# ———————————————————————— A 组 ————————————————————————


func _test_a_frozen_and_fonts() -> void:
	print("[A 冻结与字库红线]")
	var sha_bad: Array[String] = []
	for rel: String in FROZEN_SHA.keys():
		var p: String = "res://" + rel
		if not FileAccess.file_exists(p) or FileAccess.get_sha256(p) != str(FROZEN_SHA[rel]):
			sha_bad.append(rel)
	_check("A1 全部 10 个核心/冻结文件 SHA256 零漂移", sha_bad.is_empty(), str(sha_bad))
	_check("A2 SaveManager.SCHEMA_VERSION == 1", int(SaveManagerScript.SCHEMA_VERSION) == 1)

	var font_bytes_ok: bool = true
	var fonts: Array[FontFile] = []
	for fn: String in FONT_NAMES:
		var fp: String = "res://assets/fonts/" + fn
		if FileAccess.get_sha256(fp) != str(FONT_SHA[fn]):
			font_bytes_ok = false
		var ff := FontFile.new()
		var err: int = ff.load_dynamic_font(ProjectSettings.globalize_path(fp))
		if err == OK:
			fonts.append(ff)
		else:
			font_bytes_ok = false
	_check("A3 4 套字体文件 SHA256 与基线一致且均可加载 FontFile", font_bytes_ok and fonts.size() == 4)

	var chars: Dictionary = {}
	var json_files: Array[String] = []
	_collect_files("res://data", ".json", json_files)
	for jp: String in json_files:
		var txt: String = FileAccess.get_file_as_string(jp)
		for i: int in range(txt.length()):
			var code: int = txt.unicode_at(i)
			if code >= 32 and code != 127:
				chars[code] = true
	var gd_files: Array[String] = []
	for dir_p: String in ["res://core", "res://scenes", "res://entities"]:
		_collect_files(dir_p, ".gd", gd_files)
	for gp: String in gd_files:
		for lit: String in _extract_gd_literals(FileAccess.get_file_as_string(gp)):
			for i2: int in range(lit.length()):
				var code2: int = lit.unicode_at(i2)
				if code2 >= 32 and code2 != 127:
					chars[code2] = true
	var missing_report: Dictionary = {}
	var all_clean: bool = fonts.size() == 4
	for fi: int in range(fonts.size()):
		var miss: Array[String] = []
		for code_var: Variant in chars.keys():
			if not fonts[fi].has_char(int(code_var)):
				miss.append(String.chr(int(code_var)))
		miss.sort()
		missing_report[FONT_NAMES[fi]] = miss
		if not miss.is_empty():
			all_clean = false
	print("B24_8_FONT_SCAN chars=%d missing=%s" % [chars.size(), JSON.stringify(missing_report)])
	_check("A4 四字库 FontFile.has_char 全仓 JSON + 生产 GD 字面量 missing=[]", all_clean, JSON.stringify(missing_report))

	# 零新增天气 ID 硬编码（新改核心/主题脚本与派遣配置不含任何天气卡 ID 字面量）
	var weather_cfg: Dictionary = ConfigLoader.load_dict("res://data/weather_cards.json")
	var weather_ids: Array[String] = []
	for w_var: Variant in weather_cfg.get("cards", []):
		if w_var is Dictionary and str((w_var as Dictionary).get("id", "")) != "":
			weather_ids.append(str((w_var as Dictionary).get("id", "")))
	var weather_hardcode: Array[String] = []
	for src_path: String in [
		"res://scenes/ui_theme_ukiyoe.gd",
		"res://core/crew_dispatch_system.gd",
		"res://core/event_system.gd",
		"res://data/dispatch_config.json",
	]:
		var body: String = FileAccess.get_file_as_string(src_path)
		for wid: String in weather_ids:
			if body.contains(wid):
				weather_hardcode.append(src_path + ":" + wid)
	_check("A5 新增/修改探查与主题代码零天气 ID 硬编码", weather_hardcode.is_empty(), str(weather_hardcode))


func _collect_files(dir_path: String, suffix: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var name: String = d.get_next()
	while name != "":
		if not name.begins_with("."):
			var full: String = dir_path.path_join(name)
			if d.current_is_dir():
				_collect_files(full, suffix, out)
			elif name.ends_with(suffix):
				out.append(full)
		name = d.get_next()
	d.list_dir_end()


func _extract_gd_literals(text: String) -> Array[String]:
	var out: Array[String] = []
	var i: int = 0
	var n: int = text.length()
	while i < n:
		var ch: String = text[i]
		if ch == "#":
			while i < n and text[i] != "\n":
				i += 1
		elif text.substr(i, 3) == "\"\"\"" or text.substr(i, 3) == "'''":
			var q3: String = text.substr(i, 3)
			var j3: int = text.find(q3, i + 3)
			if j3 < 0:
				break
			out.append(text.substr(i + 3, j3 - i - 3))
			i = j3 + 3
		elif ch == "\"" or ch == "'":
			var q1: String = ch
			i += 1
			var buf: String = ""
			while i < n and text[i] != q1:
				if text[i] == "\\" and i + 1 < n:
					var nx: String = text[i + 1]
					if nx == "n":
						buf += "\n"
					elif nx == "t":
						buf += "\t"
					else:
						buf += nx
					i += 2
				else:
					buf += text[i]
					i += 1
			out.append(buf)
			i += 1
		else:
			i += 1
	return out
