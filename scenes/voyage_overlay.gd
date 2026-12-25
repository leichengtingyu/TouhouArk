extends CanvasLayer

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## 终局结算层：失败页沿用深色简洁结算；胜利页（victory + standard_completed）改为浮世绘和纸卷轴战报。

const FONT_BOLD_PATH := "res://assets/fonts/touhouark_serif_bold.otf"
const FONT_REG_PATH := "res://assets/fonts/touhouark_serif_regular.otf"
const PAPER_TEX_PATH := "res://assets/sprites/batch3/hud_panel_paper.png"
const VICTORY_CG_PATH := "res://assets/cg/cg_ending_victory_dawn.png"
const DEFEAT_CG_PATH := "res://assets/cg/cg_ending_defeat_adrift.png"

const INK := Color("342332")
const INK_SOFT := Color("5c4a3a")
const RUST := Color("98382a")
const GOLD_EDGE := Color("c99a3c")
const ROLLER_BG := Color("cbb98a")
const ROLLER_EDGE := Color("b89a63")
const ROLLER_LINE := Color("4a3420")
const PAPER_BG := Color("f0e6c8")
const SCROLL_W := 1160.0
const SCROLL_H := 650.0

var warning := Label.new()
var curtain := ColorRect.new()
var report := Label.new()
var resume := Button.new()
var restart := Button.new()
var retry := Button.new()
var title_button := Button.new()
var gallery_button := Button.new()
var status := Label.new()

var _host: Node = null
var _result_bg: TextureRect = null
var _result_scrim: ColorRect = null
var _center: CenterContainer = null
var _fail_box: VBoxContainer = null
var _winner_frame: Panel = null
var _winner_vbox: VBoxContainer = null
var _winner_scroll: ScrollContainer = null
var _winner_body: HBoxContainer = null
var _winner_buttons: HBoxContainer = null
var _font_bold: Font = null
var _font_reg: Font = null
var _portrait_lib: CrewArtLibrary = null
var _thumb_cache: Dictionary = {}


## 朱印：程序化绘制的方形印章（白文「凯」）。
class SealStamp extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(46, 46)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ink := Color("b3362a")
		var r := Rect2(Vector2(1.5, 1.5), size - Vector2(3.0, 3.0))
		draw_rect(r, ink, true)
		draw_rect(r.grow(-3.5), Color(1, 0.94, 0.82, 0.9), false, 1.5)
		var font: Font = ThemeDB.fallback_font
		if ResourceLoader.exists("res://assets/fonts/touhouark_serif_bold.otf"):
			font = load("res://assets/fonts/touhouark_serif_bold.otf") as Font
		var fs := 28
		var glyph := "凯"
		var ts := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var baseline := (size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		draw_string(font, Vector2((size.x - ts.x) * 0.5, baseline), glyph,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.84))


func setup(host: Node) -> void:
	_host = host
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(FONT_BOLD_PATH):
		_font_bold = load(FONT_BOLD_PATH) as Font
	if ResourceLoader.exists(FONT_REG_PATH):
		_font_reg = load(FONT_REG_PATH) as Font
	_portrait_lib = host.get("_crew_art") as CrewArtLibrary

	add_child(warning)
	warning.set_anchors_preset(Control.PRESET_TOP_WIDE)
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.offset_top = 110
	warning.theme_type_variation = &"HeadingLabel"
	warning.add_theme_color_override("font_color", Color("ffab70"))
	warning.add_theme_constant_override("outline_size", 6)
	warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warning.hide()

	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.color = Color("07121cec")
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	curtain.hide()

	_result_bg = TextureRect.new()
	_result_bg.name = "ResultCGBackdrop"
	_result_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_result_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_result_bg.hide()
	curtain.add_child(_result_bg)

	_result_scrim = ColorRect.new()
	_result_scrim.name = "ResultCGScrim"
	_result_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_scrim.color = Color(0.04, 0.03, 0.02, 0.45)
	_result_scrim.hide()
	curtain.add_child(_result_scrim)

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	curtain.add_child(_center)
	_fail_box = VBoxContainer.new()
	_fail_box.add_theme_constant_override("separation", 18)
	_center.add_child(_fail_box)
	_fail_box.add_child(report)
	report.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	report.theme_type_variation = &"HeadingLabel"
	report.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.88))
	report.add_theme_constant_override("outline_size", 4)
	_fail_box.add_child(resume)
	resume.text = "继续无尽航行"
	resume.pressed.connect(host.continue_endless)
	_fail_box.add_child(restart)
	restart.pressed.connect(host.session.restart_voyage)
	_fail_box.add_child(retry)
	retry.text = "重试本日白昼"
	retry.pressed.connect(func() -> void:
		if not host.session.retry_day():
			retry.hide()
			status.text = "无法恢复本日存档。")
	_fail_box.add_child(title_button)
	title_button.text = "返回开局界面"
	title_button.pressed.connect(host.session.return_to_title)
	# 常驻按钮必须自 setup 起即挂进场景树，避免未展示胜利卷轴的实例析构时遗留孤儿节点。
	_fail_box.add_child(gallery_button)
	gallery_button.visible = false
	_fail_box.add_child(status)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_victory_frame()
	get_viewport().size_changed.connect(_layout_victory_frame)


func _build_victory_frame() -> void:
	_winner_frame = Panel.new()
	_winner_frame.name = "VictoryScroll"
	_winner_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_winner_frame.visible = false
	_winner_frame.add_theme_stylebox_override("panel", _frame_style())
	curtain.add_child(_winner_frame)

	for side in ["left", "right"]:
		var roller := Panel.new()
		roller.mouse_filter = Control.MOUSE_FILTER_IGNORE
		roller.add_theme_stylebox_override("panel", _roller_style())
		_winner_frame.add_child(roller)
		if side == "left":
			roller.set_anchors_preset(Control.PRESET_LEFT_WIDE)
			roller.offset_left = 0
			roller.offset_right = 24
		else:
			roller.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
			roller.offset_left = -24
			roller.offset_right = 0
		roller.offset_top = 0
		roller.offset_bottom = 0
		var groove := ColorRect.new()
		groove.color = Color(ROLLER_LINE, 0.45)
		groove.mouse_filter = Control.MOUSE_FILTER_IGNORE
		roller.add_child(groove)
		groove.set_anchors_preset(Control.PRESET_FULL_RECT)
		groove.offset_left = 6
		groove.offset_right = -6
		groove.offset_top = 10
		groove.offset_bottom = -10
		groove.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for edge in ["top", "bottom"]:
			var cap := ColorRect.new()
			cap.color = ROLLER_LINE
			cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			roller.add_child(cap)
			if edge == "top":
				cap.set_anchors_preset(Control.PRESET_TOP_WIDE)
				cap.offset_top = 0
				cap.offset_bottom = 9
			else:
				cap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
				cap.offset_top = -9
				cap.offset_bottom = 0
			cap.offset_left = 0
			cap.offset_right = 0

	var paper := Panel.new()
	paper.name = "WashiPaper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_theme_stylebox_override("panel", _paper_style())
	_winner_frame.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.offset_left = 24
	paper.offset_right = -24
	paper.offset_top = 4
	paper.offset_bottom = -4

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	paper.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_winner_vbox = VBoxContainer.new()
	_winner_vbox.add_theme_constant_override("separation", 4)
	margin.add_child(_winner_vbox)


func _frame_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROLLER_BG
	sb.border_color = ROLLER_LINE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	return sb


func _roller_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROLLER_EDGE
	sb.border_color = ROLLER_LINE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	return sb


func _paper_style() -> StyleBox:
	if ResourceLoader.exists(PAPER_TEX_PATH):
		var tex := load(PAPER_TEX_PATH) as Texture2D
		if tex != null:
			var sb := StyleBoxTexture.new()
			sb.texture = tex
			sb.texture_margin_left = 24
			sb.texture_margin_right = 24
			sb.texture_margin_top = 24
			sb.texture_margin_bottom = 24
			sb.modulate_color = Color(1.0, 0.985, 0.94)
			sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
			return sb
	var flat := StyleBoxFlat.new()
	flat.bg_color = PAPER_BG
	flat.border_color = ROLLER_LINE
	flat.set_border_width_all(2)
	return flat


func _layout_victory_frame() -> void:
	if _winner_frame == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var w: float = minf(SCROLL_W, maxf(vp.x - 16.0, 320.0))
	var h: float = minf(SCROLL_H, maxf(vp.y - 16.0, 220.0))
	_winner_frame.size = Vector2(w, h)
	_winner_frame.position = Vector2(roundf((vp.x - w) * 0.5), roundf((vp.y - h) * 0.5))


func show_result(host: Node) -> void:
	_host = host
	if _portrait_lib == null:
		_portrait_lib = host.get("_crew_art") as CrewArtLibrary
	warning.hide()
	curtain.show()
	var v = host.voyage
	var scroll_won: bool = v.run_state == "victory" and v.end_reason == "standard_completed"
	_apply_result_cg(v.run_state == "victory", scroll_won)
	if scroll_won:
		_fail_box.visible = false
		_show_victory_scroll(host)
		return
	if _winner_frame != null:
		_winner_frame.visible = false
	_fail_box.visible = true
	var won: bool = v.run_state == "victory"
	var title := "航程胜利" if won else ("船体解体" if v.end_reason == "hull_destroyed" else "积水倾覆")
	var crew: CrewSystem = host._crew
	var evolved := int(crew.get_captain_card().get("form_id", "") != "")
	for member in crew.get_companions():
		evolved += int(member.card.get("form_id", "") != "")
	var deck_cols: int = crew.deck_columns()
	var deck_cells: int = int(host.call("_get_deck_cell_count"))
	report.text = "%s\n\n存活 %d 天   ·   船体 %d / %d   ·   加权水位 %.1f%%\n在船 %d 人（含船长）   ·   已进化 %d 人   ·   甲板 %d 列（%d 格）\n高潮夜累计获得 %d 玉" % [
		title, v.survived_days, host._hazards.get_hull(), host._hazards.get_hull_max(),
		host.water_ratio() * 100.0, crew.get_companion_count() + 1, evolved,
		deck_cols, deck_cells, v.jade_earned]
	if won:
		report.text += "\n" + host._hud.get_dawn_jade_reward_text()
	resume.visible = won
	restart.text = "重新开始新航行"
	retry.visible = not won and host.session.retry_slot().error == OK
	title_button.visible = host.session.has_navigation()
	gallery_button.visible = false
	status.text = ""
	_move_buttons_to(_fail_box)
	for i in range(_fail_box.get_child_count()):
		if _fail_box.get_child(i) == report:
			var order: Array[Button] = [resume, restart, retry, title_button]
			var idx := 1
			for b: Button in order:
				_fail_box.move_child(b, idx)
				idx += 1
			break
	(resume if won else (retry if retry.visible else restart)).grab_focus()


func _move_buttons_to(parent: Node) -> void:
	for b: Button in [resume, restart, retry, title_button, gallery_button]:
		if b.get_parent() != parent:
			if b.get_parent() != null:
				b.get_parent().remove_child(b)
			parent.add_child(b)


func hide_scroll_for_overlay() -> void:
	if _winner_frame != null:
		_winner_frame.visible = false


func _apply_result_cg(won: bool, scroll_won: bool) -> void:
	if _result_bg == null or _result_scrim == null:
		return
	var cg_path: String = VICTORY_CG_PATH if won else DEFEAT_CG_PATH
	var tex: Texture2D = load(cg_path) as Texture2D if ResourceLoader.exists(cg_path) else null
	_result_bg.texture = tex
	_result_bg.visible = tex != null
	_result_scrim.visible = tex != null
	if won:
		_result_bg.modulate = Color(1.0, 1.0, 1.0, 0.90)
		_result_scrim.color = Color(0.06, 0.04, 0.03, 0.42 if scroll_won else 0.58)
	else:
		_result_bg.modulate = Color(1.0, 1.0, 1.0, 0.92)
		_result_scrim.color = Color(0.03, 0.05, 0.09, 0.58)


func _show_victory_scroll(host: Node) -> void:
	_layout_victory_frame()
	_winner_frame.visible = true
	_winner_frame.move_to_front()
	_rebuild_victory_content(host)
	resume.visible = true
	resume.text = "继续无尽漂流"
	restart.visible = true
	restart.text = "开启新航程"
	retry.visible = false
	title_button.visible = host.session.has_navigation()
	gallery_button.visible = host.session.has_navigation()
	status.text = ""
	if _winner_buttons == null:
		return
	_move_buttons_to(_winner_buttons)
	var order: Array[Button] = [resume, restart, gallery_button, title_button]
	var idx := 0
	for b: Button in order:
		if b.get_parent() == _winner_buttons:
			_winner_buttons.move_child(b, idx)
			idx += 1
	_grab_focus_safe(resume)
	_layout_victory_frame.call_deferred()


func _grab_focus_safe(node: Control) -> void:
	if node != null and node.is_inside_tree():
		node.grab_focus()


func _rebuild_victory_content(host: Node) -> void:
	# 先把常驻按钮从旧容器摘出（容器销毁不能连带释放按钮），再整体释放旧卷轴内容。
	if _winner_buttons != null and is_instance_valid(_winner_buttons):
		for b: Button in [resume, restart, retry, title_button, gallery_button]:
			if b.get_parent() == _winner_buttons:
				_winner_buttons.remove_child(b)
	for child: Node in _winner_vbox.get_children():
		_winner_vbox.remove_child(child)
		child.free()
	_winner_scroll = null
	_winner_body = null
	_winner_buttons = null
	var v = host.voyage
	var crew: CrewSystem = host._crew

	# ── 卷首：题名 + 朱印 + 航程概要 ──
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	head.add_child(_make_label("航程凯旋", 36, RUST, true))
	head.add_child(SealStamp.new())
	_winner_vbox.add_child(head)
	var mode_name := "标准航程" if v.voyage_mode == "standard" else "无尽漂流"
	var diff_name: String = Difficulty.display_name(v.difficulty_id)
	var summary := _make_label("%s  ·  难度 %s  ·  存活 %d 天  ·  航程种子 %s" % [
		mode_name, diff_name, int(v.survived_days), str(host.run_seed)], 14, INK_SOFT)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.clip_text = false
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_winner_vbox.add_child(summary)

	_winner_scroll = ScrollContainer.new()
	_winner_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_winner_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_winner_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_winner_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_winner_vbox.add_child(_winner_scroll)
	_winner_body = HBoxContainer.new()
	_winner_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_winner_body.add_theme_constant_override("separation", 18)
	_winner_scroll.add_child(_winner_body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	left.add_theme_constant_override("separation", 4)
	_winner_body.add_child(left)
	_build_left_column(left, host, crew)
	var divider := ColorRect.new()
	divider.color = Color(ROLLER_LINE, 0.3)
	divider.custom_minimum_size = Vector2(2, 0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_winner_body.add_child(divider)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", 4)
	_winner_body.add_child(right)
	_build_right_column(right, host, crew, v)

	# ── 卷尾按钮栏 ──
	_winner_buttons = HBoxContainer.new()
	_winner_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_winner_buttons.add_theme_constant_override("separation", 14)
	_winner_vbox.add_child(_winner_buttons)
	_style_button(resume, true)
	_style_button(restart, false)
	_style_button(gallery_button, false)
	_style_button(title_button, false)
	gallery_button.text = "查看名作图鉴"
	if not gallery_button.pressed.is_connected(_on_gallery_pressed):
		gallery_button.pressed.connect(_on_gallery_pressed)
	_style_button(retry, false)


func _on_gallery_pressed() -> void:
	if _host == null or _host.session == null:
		return
	_host.session.open_gallery()


func _build_left_column(col: VBoxContainer, host: Node, crew: CrewSystem) -> void:
	_section(col, "船长与同行者")
	# HFlowContainer：满员/长名时自动换行，不横向撑破卷轴、不裁剪立绘与名字。
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(row)
	var captain_card: Dictionary = crew.get_captain_card()
	row.add_child(_crew_chip(captain_card, "船长"))
	for member in crew.get_companions():
		var card: Dictionary = member.card
		row.add_child(_crew_chip(card, ""))

	_section(col, "凯旋羁绊")
	_build_synergy_badges(col, crew)

	_section(col, "进化")
	var evolved := int(captain_card.get("form_id", "") != "")
	for member in crew.get_companions():
		evolved += int(str(member.card.get("form_id", "")) != "")
	var facility_count := _evolved_facility_count(crew)
	col.add_child(_wrap_label("当前进化 %d 人  ·  在船专属进化设施 %d 件" % [evolved, facility_count], 14, INK))

	_section(col, "终夜贡献")
	var merit: Dictionary = {}
	if host.feedback != null:
		merit = host.feedback.compute_night_merit()
	var merit_row := HBoxContainer.new()
	merit_row.add_theme_constant_override("separation", 10)
	merit_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(merit_row)
	if bool(merit.get("has_merit", false)):
		var mvp_id: StringName = merit.get("mvp_id", &"") as StringName
		var mvp_card: Dictionary = crew.get_registry().get_card(mvp_id) if mvp_id != &"" else {}
		merit_row.add_child(_portrait_box(mvp_card, 38, 46, str(merit.get("mvp_name", ""))))
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 2)
		# 第 19 棒精修：撑满左栏剩余宽度，让 MVP 贡献摘要单行排布（不再把「舀水」劈成两行）。
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		merit_row.add_child(info)
		var mvp_line := _make_label("MVP  %s" % str(merit.get("mvp_name", "")), 16, RUST, true)
		mvp_line.clip_text = false
		info.add_child(mvp_line)
		var c: Dictionary = merit.get("contribution", {}) as Dictionary
		var stats_line := _make_label("修补 %d · 复电 %d · 舀水 %d%%" % [
			int(c.get("repairs_completed", 0)), int(c.get("breakers_reset", 0)),
			roundi(float(c.get("water_bailed_pct", 0.0)))], 13, INK_SOFT)
		stats_line.autowrap_mode = TextServer.AUTOWRAP_OFF
		stats_line.clip_text = false
		stats_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(stats_line)
	else:
		merit_row.add_child(_wrap_label("昨夜平静", 15, INK_SOFT))


func _build_right_column(col: VBoxContainer, host: Node, crew: CrewSystem, v) -> void:
	_section(col, "船体终况")
	var physics: ShipPhysics = null
	if host._ops != null:
		physics = host._ops.physics
	var tier_label := str(physics.tier.label) if physics != null else "—"
	var load_ratio := float(physics.load_ratio) if physics != null else 0.0
	var real_water_frac: float = float(physics.real_water_fraction) if physics != null else (float(host.water_ratio()) if host != null else 0.0)
	col.add_child(_wrap_label("船体 %d / %d   ·   加权水位 %.1f%%   ·   甲板 %d 列（%d 格）" % [
		host._hazards.get_hull(), host._hazards.get_hull_max(), host.water_ratio() * 100.0,
		crew.deck_columns(), int(host.call("_get_deck_cell_count"))], 14, INK))
	var bail_v_txt := ""
	if host.get("feedback") != null and host.feedback.has_method("get_ship_total_bailed_vol"):
		bail_v_txt = "\n全船累计舀水排出 %.1f 格" % float(host.feedback.call("get_ship_total_bailed_vol"))
	col.add_child(_wrap_label("吃水档 %s（吃水载荷 %.0f%% / 实际积水占比 %.0f%%）%s" % [
		tier_label, load_ratio * 100.0, real_water_frac * 100.0, bail_v_txt], 14, INK))

	_section(col, "航行履历")
	var jade_line := "高潮夜累计奉纳玉 %d 玉" % int(v.jade_earned)
	var reward_text := ""
	if host._hud != null and host._hud.has_method("get_dawn_jade_reward_text"):
		reward_text = str(host._hud.get_dawn_jade_reward_text()).strip_edges()
	if reward_text != "":
		jade_line += "（%s）" % reward_text
	col.add_child(_wrap_label(jade_line, 14, INK))
	col.add_child(_wrap_label("累计堵漏 %d 次  ·  修窗 %d 次  ·  手动合闸 %d 次" % [
		int(v.leaks_repaired), int(v.windows_repaired), int(v.manual_breaker_resets)], 14, INK))
	if bool(v.history_incomplete):
		col.add_child(_wrap_label("旧档履历自本次载入起统计", 11, INK_SOFT))

	_section(col, "船上名作")
	_build_artworks(col, host)


const ART_THUMB_W := 132.0
const ART_THUMB_H := 74.0
const ART_CARD_GAP := 8.0
const ART_CARD_MARGIN := 2.0


func _build_artworks(col: VBoxContainer, host: Node) -> void:
	var registry: ArtworkCardRegistry = host.get_artwork_registry() if host.has_method("get_artwork_registry") else null
	var store: ArtGalleryStore = host.get_art_gallery() if host.has_method("get_art_gallery") else null
	if registry == null or store == null:
		col.add_child(_wrap_label("名作图鉴暂不可用", 13, INK_SOFT))
		return
	var mounts: Dictionary = {}
	if host._artworks != null:
		mounts = host._artworks.get_active_mounts()
	var keys: Array = mounts.keys()
	keys.sort()
	var mounted_titles: Array[String] = []
	var mounted_images: Array[String] = []
	for key: Variant in keys:
		var aid: StringName = mounts[key] as StringName
		var card: Dictionary = registry.get_card(aid)
		if card.is_empty():
			continue
		mounted_titles.append(str(card.get("title", card.get("name", str(aid)))))
		mounted_images.append(str(card.get("image", "")))
	if mounted_titles.is_empty():
		col.add_child(_wrap_label("本局未挂载名作", 13, INK_SOFT))
	else:
		# 常规 1–3 幅：132×74（16:9）画框小卡横排；超过 3 幅按可用净宽等比缩窄 / 由 HFlow 自动换行兜底。
		var count: int = mounted_titles.size()
		var thumb_w: float = ART_THUMB_W
		if count > 3:
			var avail: float = ART_THUMB_W * 3.0 + ART_CARD_GAP * 2.0
			var per_card: float = (avail - ART_CARD_GAP * float(count - 1)) / float(count)
			thumb_w = clampf(per_card - ART_CARD_MARGIN * 2.0 - 2.0, 56.0, ART_THUMB_W)
		thumb_w = floorf(thumb_w)
		var thumb_h: float = roundf(thumb_w * 9.0 / 16.0)
		if thumb_w >= ART_THUMB_W:
			thumb_h = ART_THUMB_H
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", int(ART_CARD_GAP) + 2)
		flow.add_theme_constant_override("v_separation", 8)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(flow)
		for i: int in range(count):
			flow.add_child(_artwork_card(mounted_titles[i], _thumb_for(mounted_images[i]), Vector2(thumb_w, thumb_h)))
	var unlocked: Array = store.get_unlocked_ids()
	var unlocked_set := {}
	for uid: Variant in unlocked:
		unlocked_set[StringName(str(uid))] = true
	var base_ids: Array = registry.get_base_cards()
	var base_owned := 0
	for bid: Variant in base_ids:
		if unlocked_set.has(StringName(str(bid))):
			base_owned += 1
	var variant_owned := 0
	for uid: Variant in unlocked_set.keys():
		if registry.is_variant(StringName(str(uid))):
			variant_owned += 1
	col.add_child(_wrap_label("图鉴累计：基础名作 %d / %d  ·  已解锁隐藏差分 %d 式" % [
		base_owned, base_ids.size(), variant_owned], 13, INK_SOFT))


## 轻量画框小卡：细墨边 + 16:9 缩略图，画名置于缩略图下方单行居中（过长省略，悬停 tooltip 显示完整画名）。
func _artwork_card(title: String, tex: Texture2D, thumb_size: Vector2) -> VBoxContainer:
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 2)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.tooltip_text = title
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("efe4c8")
	sb.border_color = Color(INK.r, INK.g, INK.b, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = ART_CARD_MARGIN
	sb.content_margin_right = ART_CARD_MARGIN
	sb.content_margin_top = ART_CARD_MARGIN
	sb.content_margin_bottom = ART_CARD_MARGIN
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.tooltip_text = title
	card.add_child(frame)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = thumb_size
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.tooltip_text = title
	thumb.texture = tex
	frame.add_child(thumb)
	var name_label := _make_label(title, 12, INK)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.custom_minimum_size = Vector2(thumb_size.x, 0)
	name_label.tooltip_text = title
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(name_label)
	return card


func _evolved_facility_count(crew: CrewSystem) -> int:
	var ids := {}
	if crew.forms == null:
		return 0
	for key: Variant in crew.forms.cards.keys():
		var cid := StringName(str(key))
		if not crew.is_onboard(cid):
			continue
		var spec: Dictionary = crew.forms.cards[key]
		for bid_var: Variant in CrewForms.required_blocks(spec):
			var raw := str(bid_var).strip_edges()
			if raw.is_empty():
				continue
			var bid := StringName(raw)
			if crew.is_legacy_block(bid):
				continue
			if crew.count_built_blocks(bid) > 0:
				ids[bid] = true
	return ids.size()


func _synergy_text(crew: CrewSystem) -> String:
	var lines: PackedStringArray = PackedStringArray()
	if crew.synergies != null:
		for badge_var: Variant in crew.synergies.badges:
			if not badge_var is Dictionary:
				continue
			var badge: Dictionary = badge_var
			if not bool(badge.get("active", false)):
				continue
			var members: Array = badge.get("members", [])
			var member_text := "、".join(PackedStringArray(members.map(func(m: Variant) -> String: return str(m))))
			var line := "%s（%s）" % [str(badge.get("name", "")), member_text]
			var cur: Dictionary = badge.get("current", {}) as Dictionary
			var summ := str(cur.get("summary", "")).strip_edges()
			if summ != "":
				line += " — " + summ
			lines.append(line)
	if lines.is_empty():
		return "尚无生效羁绊"
	return "；".join(lines)


## 凯旋羁绊：仅展示 active 徽章 pill（完整成员与效果收在悬停说明），紧凑成行避免撑高卷轴。
func _build_synergy_badges(col: VBoxContainer, crew: CrewSystem) -> void:
	var active: Array[Dictionary] = []
	if crew.synergies != null:
		for badge_var: Variant in crew.synergies.badges:
			if badge_var is Dictionary and bool((badge_var as Dictionary).get("active", false)):
				active.append(badge_var as Dictionary)
	if active.is_empty():
		col.add_child(_wrap_label("尚无生效羁绊", 14, INK_SOFT))
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(flow)
	for badge: Dictionary in active:
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", _badge_pill_style())
		pill.mouse_filter = Control.MOUSE_FILTER_STOP
		var members: Array = badge.get("members", [])
		var member_text := "、".join(PackedStringArray(members.map(func(m: Variant) -> String: return str(m))))
		var line := "%s（%s）" % [str(badge.get("name", "")), member_text]
		var cur: Dictionary = badge.get("current", {}) as Dictionary
		var summ := str(cur.get("summary", "")).strip_edges()
		if summ != "":
			line += " — " + summ
		pill.tooltip_text = line
		var lbl := _make_label(str(badge.get("name", "")), 12, INK)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(lbl)
		flow.add_child(pill)


func _badge_pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("e9dab2")
	sb.border_color = GOLD_EDGE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


func _crew_chip(card: Dictionary, role: String) -> VBoxContainer:
	var chip := VBoxContainer.new()
	chip.add_theme_constant_override("separation", 1)
	var card_name := str(card.get("name", ""))
	if card_name.is_empty():
		card_name = str(card.get("id", ""))
	var label_text := card_name if role.is_empty() else "%s\n%s" % [role, card_name]
	chip.add_child(_portrait_box(card, 48, 60, label_text))
	var name_label := _make_label(label_text, 11, INK)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size = Vector2(70, 0)
	name_label.clip_text = false
	chip.add_child(name_label)
	chip.tooltip_text = label_text.replace("\n", " · ")
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	return chip


func _portrait_box(card: Dictionary, w: float, h: float, tip: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(w, h)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	rect.tooltip_text = tip.replace("\n", " · ")
	rect.texture = _resolve_portrait(card)
	return rect


func _resolve_portrait(card: Dictionary) -> Texture2D:
	if _portrait_lib == null or card.is_empty():
		return null
	var keys: Array[String] = []
	var form_art := str(card.get("form_art_key", "")).strip_edges()
	if form_art != "":
		keys.append(form_art + "_idle")
	var art_key := str(card.get("art_key", "")).strip_edges()
	if art_key != "":
		keys.append(art_key + "_idle")
		keys.append(art_key.trim_prefix("crew_") + "_idle")
	var card_id := str(card.get("id", "")).strip_edges()
	if card_id != "":
		keys.append(card_id + "_idle")
		keys.append(card_id.trim_prefix("crew_") + "_idle")
	for key: String in keys:
		var tex: Texture2D = _portrait_lib.get_texture(key)
		if tex != null:
			return tex
	return null


func _thumb_for(image_path: String) -> Texture2D:
	if _thumb_cache.has(image_path):
		return _thumb_cache[image_path] as Texture2D
	var tex: Texture2D = null
	if image_path != "" and ResourceLoader.exists(image_path):
		var res: Resource = load(image_path)
		if res is Texture2D:
			tex = res as Texture2D
	_thumb_cache[image_path] = tex
	return tex


func _section(parent: Control, title: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var bar := ColorRect.new()
	bar.color = RUST
	bar.custom_minimum_size = Vector2(4, 16)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	row.add_child(_make_label(title, 16, INK, true))
	parent.add_child(row)


func _make_label(caption: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	var f: Font = _font_bold if bold else _font_reg
	if f != null:
		l.add_theme_font_override("font", f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _wrap_label(caption: String, font_size: int, color: Color) -> Label:
	var l := _make_label(caption, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = false
	l.custom_minimum_size = Vector2(120, 0)
	return l


func _style_button(btn: Button, primary: bool) -> void:
	btn.custom_minimum_size = Vector2(0, 38)
	btn.add_theme_font_size_override("font_size", 16)
	if _font_bold != null:
		btn.add_theme_font_override("font", _font_bold)
	if primary:
		UkiyoThemePack.apply_cinnabar_button(btn, 16.0, 4.0)
	else:
		UkiyoThemePack.apply_wood_button(btn, 16.0, 4.0)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(c, UkiyoThemePack.PAPER_TEXT)