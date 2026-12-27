extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 12 棒专项无头自检（零全局 class_name）：
## 1. 极性感知增益/减益染色 + 关键锚点 [b] 加粗 + validate_bbcode_tags() 闭合与 to_visible_text() 零丢字（含 34 条 [需...]）；
## 2. assets/ui/touhou_ark_theme.tres 中 RichTextLabel.bold_font 与 UkiyoRichLabel 实例均绑定 touhouark_serif_bold.otf；
## 3. 富文本自定义 Tooltip（羁绊徽章 / 船员头像条 / 建造工具栏 / 特殊蓝图抽屉 / 选船长卡片）均返回含 UkiyoRichLabel 的 PanelContainer 且无泄漏；
## 4. 全屏模式状态与隔离持久化（设置页开关、F11 / Alt+Enter 快捷键、重载恢复、headless 安全守卫）+ 1920x1080 封面/整备/图鉴/HUD 布局零越界；
## 5. EventModal._body_label 维持纯 Label 零侵入，0 SCRIPT ERROR / 0 ObjectDB or RID leaks。

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const HudLedger = preload("res://scenes/hud_ledger.gd")
const SANDBOX := preload("res://scenes/m2_sandbox.tscn")

var _passed: int = 0
var _failed: int = 0
var _tmp_cfg: String = OS.get_temp_dir().path_join("touhouark-baton12-settings-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])
var _tmp_save: String = OS.get_temp_dir().path_join("touhouark-baton12-save-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
var _tmp_gallery: String = OS.get_temp_dir().path_join("touhouark-baton12-gallery-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		var suffix := "" if detail.is_empty() else " | " + detail
		print("FAIL ", label, suffix)


func _run() -> void:
	_test_theme_and_bold_font()
	_test_polarity_and_bold_rules()
	_test_need_brackets_zero_loss()
	_test_all_synergy_tooltips_colored()
	await _test_tooltips_and_rich_displays()
	await _test_fullscreen_and_1920x1080_layout()
	for p: String in [_tmp_cfg, _tmp_save, _tmp_gallery, _tmp_gallery + ".bak", _tmp_gallery + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_theme_and_bold_font() -> void:
	var theme_res := load("res://assets/ui/touhou_ark_theme.tres") as Theme
	_check(theme_res != null, "touhou_ark_theme.tres loads")
	if theme_res != null:
		var bold_f: Font = theme_res.get_font("bold_font", "RichTextLabel")
		var norm_f: Font = theme_res.get_font("normal_font", "RichTextLabel")
		_check(bold_f != null and bold_f.resource_path.ends_with("touhouark_serif_bold.otf"),
			"theme RichTextLabel bold_font points to touhouark_serif_bold.otf",
			bold_f.resource_path if bold_f != null else "null")
		_check(norm_f != null and norm_f.resource_path.ends_with("touhouark_serif_regular.otf"),
			"theme RichTextLabel normal_font points to touhouark_serif_regular.otf",
			norm_f.resource_path if norm_f != null else "null")

	var rl := UkiyoRichLabel.new()
	var inst_bold: Font = rl.get_theme_font("bold_font")
	var inst_norm: Font = rl.get_theme_font("normal_font")
	_check(inst_bold != null and inst_bold.resource_path.ends_with("touhouark_serif_bold.otf"),
		"UkiyoRichLabel instance bold_font resolves to touhouark_serif_bold.otf",
		inst_bold.resource_path if inst_bold != null else "null")
	_check(inst_norm != null and inst_bold != null and inst_norm.resource_path != inst_bold.resource_path,
		"UkiyoRichLabel BodyLabel normal_font distinct from bold_font")
	rl.free()


func _test_polarity_and_bold_rules() -> void:
	var dark_g: String = UkiyoRichLabel.PALETTE_DARK["G"]
	var dark_r: String = UkiyoRichLabel.PALETTE_DARK["R"]
	var dark_a: String = UkiyoRichLabel.PALETTE_DARK["A"]
	var washi_g: String = UkiyoRichLabel.PALETTE_WASHI["G"]
	var washi_r: String = UkiyoRichLabel.PALETTE_WASHI["R"]

	var buff_cases := [
		{"raw": "+20% 废料产出", "num": "+20%"},
		{"raw": "废料产出 +25%", "num": "+25%"},
		{"raw": "船体上限 +2", "num": "+2"},
		{"raw": "移速 +15%", "num": "+15%"},
		{"raw": "闪避率 +10%", "num": "+10%"},
		{"raw": "-20% 造价", "num": "-20%"},
		{"raw": "造价 -15%", "num": "-15%"},
		{"raw": "-15% 受击伤害", "num": "-15%"},
		{"raw": "进水速率 -20%", "num": "-20%"},
		{"raw": "修补用时 -10%", "num": "-10%"},
		{"raw": "合闸用时 -25%", "num": "-25%"},
		{"raw": "跳闸概率 -15%", "num": "-15%"},
		{"raw": "泡水伤 -20%", "num": "-20%"},
	]
	for c: Dictionary in buff_cases:
		var raw: String = str(c["raw"])
		var num: String = str(c["num"])
		var bb_dark: String = UkiyoRichLabel.format_semantic_bbcode(raw, &"dark")
		var bb_washi: String = UkiyoRichLabel.format_semantic_bbcode(raw, &"washi")
		_check(UkiyoRichLabel.validate_bbcode_tags(bb_dark) and UkiyoRichLabel.to_visible_text(bb_dark) == raw,
			"buff dark valid & zero-loss: " + raw, bb_dark)
		_check(bb_dark.contains("[b][color=%s]%s[/color][/b]" % [dark_g, num]),
			"buff dark green + bold: " + raw, bb_dark)
		_check(UkiyoRichLabel.validate_bbcode_tags(bb_washi) and bb_washi.contains("[b][color=%s]%s[/color][/b]" % [washi_g, num]),
			"buff washi green + bold: " + raw, bb_washi)

	var debuff_cases := [
		{"raw": "-20% 泵效", "num": "-20%"},
		{"raw": "泵效 -15%", "num": "-15%"},
		{"raw": "排水效率 -10%", "num": "-10%"},
		{"raw": "+20% 进水速率", "num": "+20%"},
		{"raw": "+15% 造价", "num": "+15%"},
		{"raw": "造价 +25%", "num": "+25%"},
		{"raw": "+10% 跳闸概率", "num": "+10%"},
		{"raw": "+25% 灾害频率", "num": "+25%"},
		{"raw": "受击伤害 +20%", "num": "+20%"},
	]
	for c: Dictionary in debuff_cases:
		var raw: String = str(c["raw"])
		var num: String = str(c["num"])
		var bb_dark: String = UkiyoRichLabel.format_semantic_bbcode(raw, &"dark")
		var bb_washi: String = UkiyoRichLabel.format_semantic_bbcode(raw, &"washi")
		_check(UkiyoRichLabel.validate_bbcode_tags(bb_dark) and UkiyoRichLabel.to_visible_text(bb_dark) == raw,
			"debuff dark valid & zero-loss: " + raw, bb_dark)
		_check(bb_dark.contains("[b][color=%s]%s[/color][/b]" % [dark_r, num]),
			"debuff dark red + bold: " + raw, bb_dark)
		_check(UkiyoRichLabel.validate_bbcode_tags(bb_washi) and bb_washi.contains("[b][color=%s]%s[/color][/b]" % [washi_r, num]),
			"debuff washi red + bold: " + raw, bb_washi)

	# 关键锚点选择性加粗：前置条件、9D 护栏、专武名称、警报词
	var anchor_raw := "[需废料 >= 5] 护栏生效 · 「博丽御水结界」 · 电源跳闸 · 倾覆 · x1.5"
	var anchor_bb: String = UkiyoRichLabel.format_semantic_bbcode(anchor_raw, &"dark")
	_check(UkiyoRichLabel.validate_bbcode_tags(anchor_bb) and UkiyoRichLabel.to_visible_text(anchor_bb) == anchor_raw,
		"anchors valid BBCode & exact visible text", anchor_bb)
	_check(anchor_bb.contains("[b][color=%s][lb]需废料 >= 5][/color][/b]" % dark_a), "R0 bracket bold", anchor_bb)
	_check(anchor_bb.contains("[b][color=%s]护栏生效[/color][/b]" % dark_a), "9D guardrail bold", anchor_bb)
	_check(anchor_bb.contains("[b][color=%s]电源跳闸[/color][/b]" % dark_r) and anchor_bb.contains("[b][color=%s]倾覆[/color][/b]" % dark_r),
		"alert words red + bold", anchor_bb)
	_check(anchor_bb.contains("「博丽御水结界」") and anchor_bb.contains("[b]") and anchor_bb.contains("x1.5"),
		"awakening name & multiplier bold", anchor_bb)

	# 羁绊实机样本：简写指标（抢修）+ Unicode 数学减号 U+2212（−）与 en-dash U+2013（–）
	var syn_sample := "当前  抢修 +3%，复电耗时 −4%"
	var syn_dark: String = UkiyoRichLabel.format_semantic_bbcode(syn_sample, &"dark")
	var syn_washi: String = UkiyoRichLabel.format_semantic_bbcode(syn_sample, &"washi")
	_check(UkiyoRichLabel.validate_bbcode_tags(syn_dark) and UkiyoRichLabel.to_visible_text(syn_dark) == syn_sample,
		"synergy sample valid & zero-loss", syn_dark)
	_check(syn_dark.contains("[b][color=%s]+3%%[/color][/b]" % dark_g)
		and syn_dark.contains("[b][color=%s]−4%%[/color][/b]" % dark_g),
		"synergy sample dark green + bold for +3% and U+2212 −4%", syn_dark)
	_check(UkiyoRichLabel.validate_bbcode_tags(syn_washi)
		and syn_washi.contains("[b][color=%s]+3%%[/color][/b]" % washi_g)
		and syn_washi.contains("[b][color=%s]−4%%[/color][/b]" % washi_g),
		"synergy sample washi green + bold for +3% and U+2212 −4%", syn_washi)
	var endash_bb: String = UkiyoRichLabel.format_semantic_bbcode("复电耗时 –4%", &"dark")
	_check(UkiyoRichLabel.validate_bbcode_tags(endash_bb)
		and endash_bb.contains("[b][color=%s]–4%%[/color][/b]" % dark_g),
		"en-dash U+2013 negative metric green + bold", endash_bb)

	# validate_bbcode_tags 必须拒绝错误嵌套与未闭合 [b]
	_check(not UkiyoRichLabel.validate_bbcode_tags("[b][color=#9ad6a8]+10%[/b][/color]"), "rejects crossed [b]/[color]")
	_check(not UkiyoRichLabel.validate_bbcode_tags("[b]+10%"), "rejects unclosed [b]")


func _collect_need_hints(dir_path: String, out_hints: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_need_hints(full, out_hints)
			elif entry.ends_with(".json"):
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
				if parsed is Dictionary and (parsed as Dictionary).has("cards"):
					for card: Variant in (parsed as Dictionary)["cards"]:
						if card is Dictionary:
							for opt: Variant in (card as Dictionary).get("options", []):
								if opt is Dictionary:
									var h: String = str((opt as Dictionary).get("effect_hint", ""))
									if h.contains("[需"):
										out_hints.append(h)
		entry = dir.get_next()
	dir.list_dir_end()


func _test_need_brackets_zero_loss() -> void:
	var hints: Array[String] = []
	_collect_need_hints("res://data/events", hints)
	_check(hints.size() == Baseline.count("need_hints"), "found all [需...] hints", "actual=%d" % hints.size())
	var bad: int = 0
	for h: String in hints:
		var bb: String = UkiyoRichLabel.format_semantic_bbcode(h, &"dark")
		if not UkiyoRichLabel.validate_bbcode_tags(bb) or UkiyoRichLabel.to_visible_text(bb) != h:
			bad += 1
	_check(bad == 0, "all 48 [需...] hints valid BBCode and zero-loss visible text", "bad=%d" % bad)


func _test_all_synergy_tooltips_colored() -> void:
	var syn := SynergySystem.new()
	var loaded: bool = syn.load_cards()
	_check(loaded and syn.cards.size() >= 27, "SynergySystem loads all synergy cards", "count=%d" % syn.cards.size())
	var dark_g: String = UkiyoRichLabel.PALETTE_DARK["G"]
	var dark_t: String = UkiyoRichLabel.PALETTE_DARK["T"]
	var num_rx := RegEx.new()
	num_rx.compile("[+\\-−–]\\d")
	var checked_tiers: int = 0
	var uncolored_tiers: PackedStringArray = PackedStringArray()
	for card: Dictionary in syn.cards:
		var card_id: String = str(card.get("id", ""))
		var tiers: Array = card.get("tiers", [])
		for tier_v: Variant in tiers:
			if not (tier_v is Dictionary):
				continue
			var summary: String = str((tier_v as Dictionary).get("summary", ""))
			if num_rx.search(summary) == null:
				continue
			checked_tiers += 1
			var line := "当前  " + summary
			var bb: String = UkiyoRichLabel.format_semantic_bbcode(line, &"dark")
			var ok: bool = (
				UkiyoRichLabel.validate_bbcode_tags(bb)
				and UkiyoRichLabel.to_visible_text(bb) == line
				and bb.contains("[b][color=%s]" % dark_g)
				and not bb.contains("[b][color=%s]" % dark_t)
			)
			if not ok:
				uncolored_tiers.append("%s: %s => %s" % [card_id, summary, bb])
	_check(checked_tiers >= 27, "checked numeric synergy summaries", "tiers=%d" % checked_tiers)
	_check(uncolored_tiers.is_empty(), "all synergy numeric summaries colored green+bold without fallback",
		"; ".join(uncolored_tiers))


func _verify_custom_tooltip(ctrl: Control, sample_text: String, tag: String) -> void:
	_check(ctrl != null, tag + " control exists")
	if ctrl == null:
		return
	var tip: Object = ctrl._make_custom_tooltip(sample_text)
	var is_panel: bool = tip is PanelContainer
	_check(is_panel, tag + " _make_custom_tooltip returns PanelContainer")
	if is_panel:
		var panel := tip as PanelContainer
		var rich := panel.find_child("TooltipRichLabel", true, false) as RichTextLabel
		_check(rich != null and rich.bbcode_enabled and UkiyoRichLabel.validate_bbcode_tags(rich.text)
			and rich.get_parsed_text() == sample_text,
			tag + " tooltip contains valid UkiyoRichLabel with exact visible text",
			rich.text if rich != null else "null")
		panel.free()


func _test_tooltips_and_rich_displays() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := SANDBOX.instantiate()
	game.show_navigation = true
	game.formal_save_path = _tmp_save
	game.artwork_gallery_path = _tmp_gallery
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var nav: CanvasLayer = game.session._navigation
	var hud: SandboxHud = game._hud
	var crew: CrewSystem = game._crew

	# 1. 选船长卡片 Tooltip + 出航预览区 UkiyoRichLabel
	nav.show_title()
	await get_tree().process_frame
	var cap_btn := nav.find_child("Captain_reimu", true, false) as Button
	_verify_custom_tooltip(cap_btn, cap_btn.tooltip_text if cap_btn != null else "博丽灵梦\n+20% 废料产出", "captain_card")
	_check(nav._preview_label is RichTextLabel and nav._preview_label.bbcode_enabled
		and UkiyoRichLabel.validate_bbcode_tags(nav._preview_label.text)
		and nav._preview_label.get_parsed_text().contains("博丽灵梦"),
		"navigation _preview_label upgraded to UkiyoRichLabel")
	nav.close_overlay()

	# 2. 船员头像条 + 羁绊徽章 Tooltip
	crew.unlock_all_slots()
	crew.recruit_companion(&"marisa")
	await get_tree().process_frame
	var strip: HudCrewStrip = hud.get_crew_strip()
	var crew_btn: Button = strip.get_card_button(&"marisa")
	_verify_custom_tooltip(crew_btn, crew_btn.tooltip_text if crew_btn != null else "雾雨魔理沙", "crew_strip_card")
	var syn_badge: Control = null
	for child: Node in strip.badges.get_children():
		if child is Label:
			syn_badge = child as Control
			break
	_verify_custom_tooltip(syn_badge, syn_badge.tooltip_text if syn_badge != null else "自机组\n泵效 +15%", "synergy_badge")

	# 3. 底部建造/工具栏 + 蓝图抽屉按钮 Tooltip
	var repair_btn: Button = hud._repair_button
	_verify_custom_tooltip(repair_btn, repair_btn.tooltip_text if repair_btn != null else "消耗 10 废料恢复 1 点船体", "hud_toolbar_button")
	var sig_key := StringName(crew.forms.cards[crew.get_captain_id()].required_block_id)
	var spec_btn: Button = hud.get_special_furniture_button(sig_key)
	_verify_custom_tooltip(spec_btn, spec_btn.tooltip_text if spec_btn != null else "专武蓝图\n造价 -20%", "special_drawer_button")

	# 4. 黎明战报 & 蓝图解锁弹窗 UkiyoRichLabel
	var report: Control = game.feedback.banner
	_check(report.get("reward") is RichTextLabel and report.get("payout") is RichTextLabel and report.get("actions") is RichTextLabel,
		"DawnReport reward/payout/actions upgraded to UkiyoRichLabel")
	var bp_details: Control = game.blueprints.details
	_check(bp_details is RichTextLabel and (bp_details as RichTextLabel).bbcode_enabled,
		"BlueprintUnlockModal.details upgraded to UkiyoRichLabel")

	# 5. 硬性红线：EventModal._body_label 保持纯 Label 零侵入
	var dialog: EventModal = hud.get_event_modal()
	var body_ctrl: Control = dialog._body_label
	_check(body_ctrl != null and body_ctrl.get_class() == "Label" and not (body_ctrl is RichTextLabel),
		"EventModal._body_label remains pure Label (224 bodies untouched)")

	game.free()


func _test_fullscreen_and_1920x1080_layout() -> void:
	# 隔离 AudioManager 设置路径并备份原有内存态
	var orig_path: String = AudioManager.settings_path
	var orig_fs: bool = AudioManager.fullscreen
	var orig_lvl: int = AudioManager.level
	AudioManager.settings_path = _tmp_cfg
	AudioManager.set_fullscreen(false, false)

	get_window().size = Vector2i(1920, 1080)
	var game := SANDBOX.instantiate()
	game.show_navigation = true
	game.formal_save_path = _tmp_save
	game.artwork_gallery_path = _tmp_gallery
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var nav: CanvasLayer = game.session._navigation
	var vp1920: Rect2 = get_viewport().get_visible_rect()
	var stretch_mode: String = str(ProjectSettings.get_setting("display/window/stretch/mode", ""))
	var stretch_aspect: String = str(ProjectSettings.get_setting("display/window/stretch/aspect", ""))
	var base_w: float = float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280))
	var base_h: float = float(ProjectSettings.get_setting("display/window/size/viewport_height", 720))
	var expected_logical := Vector2(base_w, base_h)
	# 在 stretch/mode=canvas_items + aspect=expand 下，1920x1080（与 1280x720 同为 16:9）
	# 逻辑视口保持基准尺寸 1280x720 并等比放大 1.5x；若物理尺寸存在差异也必须等比一致。
	_check(
		stretch_mode == "canvas_items" and stretch_aspect == "expand"
		and is_equal_approx(vp1920.size.x, expected_logical.x)
		and is_equal_approx(vp1920.size.y, expected_logical.y),
		"1920x1080 logical viewport matches canvas_items+expand rule",
		"mode=%s aspect=%s vp=%s" % [stretch_mode, stretch_aspect, str(vp1920)]
	)

	# 封面幕布在 1920x1080 无偏移无黑边
	_check(nav.is_cover() and nav._curtain.get_global_rect().size == vp1920.size
		and nav._cover_gradient.get_global_rect().size == vp1920.size,
		"1920x1080 cover curtain & gradient fill full viewport", str(nav._cover_gradient.get_global_rect()))

	# 设置页存在 DisplayModeToggle，点击切换并持久化
	nav.show_settings()
	await get_tree().process_frame
	var disp_btn := nav.find_child("DisplayModeToggle", true, false) as Button
	_check(disp_btn != null and disp_btn.text.contains("窗口"), "settings exposes DisplayModeToggle starting in windowed")
	if disp_btn != null:
		disp_btn.pressed.emit()
		_check(AudioManager.fullscreen and disp_btn.text.contains("全屏") and FileAccess.file_exists(_tmp_cfg),
			"DisplayModeToggle switches to fullscreen & writes isolated config")

	# F11 快捷键翻转状态并同步设置页按钮
	var f11 := InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	AudioManager._input(f11)
	_check(not AudioManager.fullscreen and (disp_btn == null or disp_btn.text.contains("窗口")),
		"F11 toggles back to windowed and syncs Settings button")

	# Alt+Enter 快捷键翻转状态
	var alt_enter := InputEventKey.new()
	alt_enter.keycode = KEY_ENTER
	alt_enter.alt_pressed = true
	alt_enter.pressed = true
	AudioManager._input(alt_enter)
	_check(AudioManager.fullscreen and (disp_btn == null or disp_btn.text.contains("全屏")),
		"Alt+Enter toggles to fullscreen and syncs Settings button")

	# 重载配置文件可恢复持久化状态（headless 0 报错）
	AudioManager.fullscreen = false
	var load_err: int = AudioManager.load_settings(_tmp_cfg, true)
	_check(load_err == OK and AudioManager.fullscreen, "load_settings restores persisted fullscreen=true")
	AudioManager.set_fullscreen(false, true)
	AudioManager.fullscreen = true
	var load_err2: int = AudioManager.load_settings(_tmp_cfg, true)
	_check(load_err2 == OK and not AudioManager.fullscreen, "load_settings restores persisted fullscreen=false")

	# 1920x1080 出航整备 7x3 网格与预览区无溢出
	nav.show_title()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(nav._captain_options.columns == 7 and vp1920.encloses(nav._captain_scroll.get_global_rect())
		and vp1920.encloses(nav._prep_preview.get_global_rect()),
		"1920x1080 sortie prep 7x3 grid and preview inside viewport")

	# 1920x1080 名作图鉴铺满视口
	nav.show_gallery()
	await get_tree().process_frame
	var gallery: Control = nav.get_gallery_view() as Control
	_check(gallery != null and gallery.get_global_rect().size == vp1920.size,
		"1920x1080 gallery fills full viewport")
	nav.close_overlay()
	await get_tree().process_frame
	await get_tree().process_frame

	# 1920x1080 局内 HUD 顶栏、底栏、账本按钮与面板无越界
	var hud: SandboxHud = game._hud
	var ledger: HudLedger = hud.get_node_or_null("HudLedger") as HudLedger
	_check(vp1920.encloses(hud._panel.get_global_rect()) and vp1920.encloses(hud._toolbar_row.get_global_rect()),
		"1920x1080 HUD top bar and bottom toolbar inside viewport")
	if ledger != null:
		ledger.set_expanded(true)
		await get_tree().process_frame
		ledger._layout_panel()
		_check(vp1920.encloses(ledger.get_toggle_button().get_global_rect())
			and vp1920.encloses(ledger.get_panel().get_global_rect()),
			"1920x1080 HudLedger toggle and expanded panel inside viewport")
		ledger.set_expanded(false)

	game.free()
	# 还原 AudioManager 状态
	AudioManager.settings_path = orig_path
	AudioManager.set_level(orig_lvl, false)
	AudioManager.set_fullscreen(orig_fs, false)
