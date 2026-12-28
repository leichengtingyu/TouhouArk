extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 10C 棒专项无头自检：
## 1. UkiyoRichLabel R0-R13 全部规则代表用例 + BBCode 标签闭合合法性校验（dark 与 washi 双配色）；
## 2. 遍历实库全部含 "[需" 的 34 条 event effect_hint：可见内容完整无丢字、无未转义标签；
## 3. 遍历 235 条事件剧情正文展示路径：确认 EventBodyLabel 为纯 Label 且正文未经 BBCode 上色器改写；
## 4. scenes/hud_ledger.gd 完整性断言：7 组 28 行齐备、默认折叠不遮挡、展开消费 ModifierStack.entries_for()、
##    9D 护栏生效时读数与提示一致、1280x720 与 768x640 下不越界、Esc 收起；
## 5. 羁绊徽章 Tooltip 档位阶梯与满档人数动态生成断言。

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const HudLedger = preload("res://scenes/hud_ledger.gd")

var passed: int = 0
var failed: int = 0


func check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		var suffix := "" if detail.is_empty() else " | " + detail
		print("FAIL ", label, suffix)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_rich_label_rules()
	_test_all_need_brackets_in_events()
	await _test_event_body_untouched()
	await _test_hud_ledger()
	_test_baton21b_ledger_compound()
	await _test_prep_page_synergies_match_system()
	_test_synergy_tooltip_ladder()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _test_rich_label_rules() -> void:
	var cases := [
		{"name": "R0 leading condition", "raw": "[需废料 >= 5] 废料 -5", "expect_sub": "[lb]需废料"},
		{"name": "R1 scrap +/-", "raw": "废料 +12 · 废料 -5", "expect_col": UkiyoRichLabel.PALETTE_DARK["G"]},
		{"name": "R2 jade +/-", "raw": "奉纳玉 +2 · 灵玉 -1", "expect_col": UkiyoRichLabel.PALETTE_DARK["J"]},
		{"name": "R3 hull +/-", "raw": "船体耐久 +1 · 船体 -1", "expect_col": UkiyoRichLabel.PALETTE_DARK["R"]},
		{"name": "R4 repair time -good +bad", "raw": "今夜修补耗时 -20% · 修补耗时 +4s", "expect_col": UkiyoRichLabel.PALETTE_DARK["G"]},
		{"name": "R5 inflow rate -good +bad", "raw": "破洞进水速率 -15% · 进水率 +10%", "expect_col": UkiyoRichLabel.PALETTE_DARK["R"]},
		{"name": "R6 drain efficiency", "raw": "全船排水效率 +12%", "expect_col": UkiyoRichLabel.PALETTE_DARK["G"]},
		{"name": "R7 trip threshold", "raw": "今夜跳闸阈值 +10%", "expect_col": UkiyoRichLabel.PALETTE_DARK["G"]},
		{"name": "R8 pump efficiency", "raw": "同舱泵效 -12%", "expect_col": UkiyoRichLabel.PALETTE_DARK["R"]},
		{"name": "R9 crisis spawn & mult", "raw": "危机刷新倍率 +25% · ×2.5", "expect_col": UkiyoRichLabel.PALETTE_DARK["R"]},
		{"name": "R10 time words", "raw": "今夜 3 天内 本局 永久 每日 黎明", "expect_col": UkiyoRichLabel.PALETTE_DARK["I"]},
		{"name": "R11 mechanic words", "raw": "高潮夜 羁绊 觉醒 专武 名作 招募 编制", "expect_col": UkiyoRichLabel.PALETTE_DARK["T"]},
		{"name": "R12 compare words", "raw": ">= 5 上限 封顶 保底 翻倍 减半", "expect_col": UkiyoRichLabel.PALETTE_DARK["M"]},
		{"name": "R13 plain duration", "raw": "持续 20s 或 35 秒", "expect_col": UkiyoRichLabel.PALETTE_DARK["T"]},
	]
	for c: Dictionary in cases:
		var raw: String = str(c["raw"])
		var bb: String = UkiyoRichLabel.format_semantic_bbcode(raw, &"dark")
		check(UkiyoRichLabel.validate_bbcode_tags(bb), str(c["name"]) + " valid tags", bb)
		check(UkiyoRichLabel.to_visible_text(bb) == raw, str(c["name"]) + " visible exact", bb)
		if c.has("expect_sub"):
			check(bb.contains(str(c["expect_sub"])), str(c["name"]) + " escaped bracket", bb)
		if c.has("expect_col"):
			check(bb.contains("[color=%s]" % str(c["expect_col"])), str(c["name"]) + " color hit", bb)

	var washi_bb: String = UkiyoRichLabel.format_semantic_bbcode("废料 +10 · 船体 -1", &"washi")
	check(UkiyoRichLabel.validate_bbcode_tags(washi_bb) and washi_bb.contains(UkiyoRichLabel.PALETTE_WASHI["G"]), "washi palette works", washi_bb)

	var rl := UkiyoRichLabel.new()
	check(rl.bbcode_enabled and rl.fit_content and not rl.scroll_active and rl.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and rl.mouse_filter == Control.MOUSE_FILTER_IGNORE, "UkiyoRichLabel init constraints")
	rl.free()


func _collect_event_hints(dir_path: String, out_hints: Array[String], out_bodies: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_event_hints(full, out_hints, out_bodies)
			elif entry.ends_with(".json"):
				var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(full))
				if parsed is Dictionary and (parsed as Dictionary).has("cards"):
					for card: Variant in (parsed as Dictionary)["cards"]:
						if card is Dictionary:
							out_bodies.append(str((card as Dictionary).get("body", "")))
							for opt: Variant in (card as Dictionary).get("options", []):
								if opt is Dictionary:
									var h: String = str((opt as Dictionary).get("effect_hint", ""))
									if h.contains("[需"):
										out_hints.append(h)
		entry = dir.get_next()
	dir.list_dir_end()


func _test_all_need_brackets_in_events() -> void:
	var hints: Array[String] = []
	var bodies: Array[String] = []
	_collect_event_hints("res://data/events", hints, bodies)
	check(hints.size() == Baseline.count("need_hints"), "found expected event effect_hints with [需", "actual=%d" % hints.size())
	var bad: int = 0
	for h: String in hints:
		var bb: String = UkiyoRichLabel.format_semantic_bbcode(h, &"dark")
		if not UkiyoRichLabel.validate_bbcode_tags(bb) or UkiyoRichLabel.to_visible_text(bb) != h:
			bad += 1
			print("BAD HINT: ", h, " => ", bb)
	check(bad == 0, "all 48 [需...] hints preserve visible text with valid BBCode", "bad=%d" % bad)
	# 25d 授权同步：合入 25a/25c 后事件卡总数 319。
	check(bodies.size() == Baseline.count("events_cards"), "found exact 676 event bodies", "actual=%d" % bodies.size())


func _test_event_body_untouched() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var dialog: EventModal = game._hud.get_event_modal()
	var body_node: Control = dialog._body_label
	check(body_node != null and body_node.get_class() == "Label" and not (body_node is RichTextLabel), "EventBodyLabel stays plain Label (excluded from BBCode)")
	var events: EventSystem = game._event_system
	var all_cards: Array = events.get_registry().get_all_cards()
	# Keep the real EventSystem -> EventModal path, including option visibility,
	# speaker tags and art. No options are resolved in this synchronous pass.
	# Avoid refreshing the rest of the ship and the build drawer on every close.
	EventBus.event_modal_opened.disconnect(game._on_event_modal_opened)
	EventBus.event_modal_closed.disconnect(game._on_event_modal_closed)
	EventBus.event_modal_closed.disconnect(game._hud._on_event_state_updated_closed)
	var displayed_cards: int = 0
	var checked_bodies: int = 0
	var recruit_suffix_count: int = 0
	for entry: Dictionary in all_cards:
		var expected_body: String = str(entry.get("body", ""))
		var is_visitor: bool = str(entry.get("pool", "")) == EventCardRegistry.POOL_GALLERY_VISIT
		if is_visitor:
			dialog.show_card(entry)
		else:
			events.trigger_card(entry.id, {})
		if dialog.visible and dialog._current_card_data.get("id") == entry.id:
			displayed_cards += 1
		var actual_text: String = dialog._body_label.text
		var body_ok: bool = actual_text == expected_body
		if not body_ok and actual_text.begins_with(expected_body + "\n"):
			var suffix: String = actual_text.substr(expected_body.length() + 1)
			# event_modal.gd:431-432 appends pure-text "\n<name>  ·  <tags>" for recruit_crew cards.
			body_ok = suffix.contains("  ·  ") and not suffix.is_empty()
			if body_ok:
				recruit_suffix_count += 1
		var no_bbcode: bool = not actual_text.contains("[color=") and not actual_text.contains("[/color]") and not actual_text.contains("[lb]") and not actual_text.contains("[b]") and not actual_text.contains("[/b]")
		if body_ok and no_bbcode:
			checked_bodies += 1
		if is_visitor:
			dialog.hide_modal()
		else:
			events.close_modal_without_option()
	EventBus.event_modal_opened.connect(game._on_event_modal_opened)
	EventBus.event_modal_closed.connect(game._on_event_modal_closed)
	EventBus.event_modal_closed.connect(game._hud._on_event_state_updated_closed)
	check(displayed_cards == all_cards.size(), "each body came from the requested visible card", "displayed=%d" % displayed_cards)
	check(checked_bodies == all_cards.size() and all_cards.size() == Baseline.count("events_cards"), "all 676 event bodies untouched by BBCode", "checked=%d total=%d recruit_suffix=%d" % [checked_bodies, all_cards.size(), recruit_suffix_count])
	game.free()


func _test_hud_ledger() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := preload("res://scenes/m2_sandbox.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var ledger: HudLedger = game._hud.get_node_or_null("HudLedger") as HudLedger
	check(ledger != null, "HudLedger mounted on SandboxHud")
	if ledger == null:
		game.free()
		return
	check(not ledger.is_expanded() and not ledger.get_panel().visible, "HudLedger starts collapsed")

	# 注入极端经济修饰器触发全部三条 9D 护栏
	var stack: ModifierStack = game._flood.get_stat_modifier_stack()
	stack.set_modifier(&"test_guardrail", &"scrap_cost_mult", ModifierStack.Op.MULT, -0.8, -1.0, 0)
	stack.set_modifier(&"test_guardrail", &"scrap_gain_mult", ModifierStack.Op.MULT, 2.5, -1.0, 0)
	stack.set_modifier(&"test_guardrail", &"scrap_daily_bonus", ModifierStack.Op.ADD, 25.0, -1.0, 0)

	ledger.set_expanded(true)
	await get_tree().process_frame
	var rows: Array[Dictionary] = ledger.get_cached_rows()
	check(rows.size() == 28, "HudLedger has exact 28 rows", "actual=%d" % rows.size())
	var groups := {}
	for r: Dictionary in rows:
		groups[str(r["group"])] = true
	check(groups.size() == 7, "HudLedger has exact 7 groups", "actual=%d" % groups.size())

	var row21_detail: String = str(rows[20]["detail"])
	var row21_val: String = str(rows[20]["value"])
	check(row21_detail.contains("test_guardrail"), "ledger consumes ModifierStack.entries_for()", row21_detail)
	check(row21_val.contains("×2.00") and row21_val.contains("×0.50") and row21_val.contains("+12"), "ledger reflects 9D guardrail clamps", row21_val)
	check(row21_detail.contains("护栏生效"), "ledger marks guardrail active", row21_detail)

	stack.set_modifier(&"test_add_cn", &"power_trip_threshold_pct", ModifierStack.Op.ADD, 12.0, -1.0, 0)
	stack.set_modifier(&"test_mult_cn", &"power_trip_threshold_pct", ModifierStack.Op.MULT, 0.45, -1.0, 0)
	stack.set_modifier(&"test_override_cn", &"power_trip_delay_seconds", ModifierStack.Op.OVERRIDE, 4.5, -1.0, 2)
	ledger.refresh_now()
	var localized_rows: Array[Dictionary] = ledger.get_cached_rows()
	var all_ledger_text := ""
	for r: Dictionary in localized_rows:
		all_ledger_text += "%s | %s | %s\n" % [str(r.get("name", "")), str(r.get("value", "")), str(r.get("detail", ""))]
	check(localized_rows.size() == 28, "HudLedger still has exact 28 rows with all op kinds")
	check(not all_ledger_text.contains("MULT") and not all_ledger_text.contains("ADD") and not all_ledger_text.contains("OVERRIDE"),
		"ledger 28 rows contain no MULT/ADD/OVERRIDE operator tokens", all_ledger_text)
	check(not all_ledger_text.to_lower().contains("vol"), "ledger 28 rows keep zero vol token")
	check(str(localized_rows[10]["detail"]).contains("+45%") and str(localized_rows[10]["detail"]).contains("+12.00")
		and str(localized_rows[11]["detail"]).contains("固定为 4.50"),
		"ledger renders MULT as %, ADD as signed number, OVERRIDE in Chinese", str(localized_rows[10]["detail"]) + " / " + str(localized_rows[11]["detail"]))
	stack.remove_source(&"test_add_cn")
	stack.remove_source(&"test_mult_cn")
	stack.remove_source(&"test_override_cn")

	var vp1280 := get_viewport().get_visible_rect()
	ledger._layout_panel()
	await get_tree().process_frame
	check(vp1280.encloses(ledger.get_panel().get_global_rect()), "ledger fits 1280x720", str(ledger.get_panel().get_global_rect()))
	_check_ledger_toggle_no_overlap(game, ledger, "1280x720")

	get_window().size = Vector2i(768, 640)
	await get_tree().process_frame
	await get_tree().process_frame
	ledger._layout_panel()
	var vp768 := get_viewport().get_visible_rect()
	check(vp768.encloses(ledger.get_panel().get_global_rect()), "ledger fits 768x640", str(ledger.get_panel().get_global_rect()))
	_check_ledger_toggle_no_overlap(game, ledger, "768x640")

	# Esc 收起
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	ledger._unhandled_input(esc)
	check(not ledger.is_expanded() and not ledger.get_panel().visible, "Esc collapses HudLedger")

	stack.remove_source(&"test_guardrail")
	game.free()


func _check_ledger_toggle_no_overlap(game: Node, ledger: HudLedger, vp_tag: String) -> void:
	var btn := ledger.get_toggle_button()
	var btn_rect: Rect2 = btn.get_global_rect()
	var vp := get_viewport().get_visible_rect()
	check(vp.encloses(btn_rect), "LedgerToggleButton inside %s" % vp_tag, str(btn_rect))
	var top_bar := game._hud.get_node_or_null("HudPanel") as Control
	check(top_bar != null and top_bar.is_visible_in_tree(), "HudPanel visible at %s" % vp_tag)
	if top_bar != null:
		check(not btn_rect.intersects(top_bar.get_global_rect()), "LedgerToggleButton avoids HudPanel at %s" % vp_tag, "btn=%s top=%s" % [str(btn_rect), str(top_bar.get_global_rect())])
	var weather_lbl := game._hud.get_node_or_null("WeatherForecastLabel") as Control
	check(weather_lbl != null, "WeatherForecastLabel exists at %s" % vp_tag)
	if weather_lbl != null:
		check(weather_lbl.is_visible_in_tree(), "WeatherForecastLabel visible_in_tree at %s" % vp_tag)
		var weather_rect: Rect2 = weather_lbl.get_global_rect()
		check(weather_rect.size.x > 0.0 and weather_rect.size.y > 0.0, "WeatherForecastLabel rect valid at %s" % vp_tag, str(weather_rect))
		check(btn_rect.position.y >= weather_rect.end.y + 4.0, "LedgerToggleButton below WeatherForecastLabel (+4px) at %s" % vp_tag, "btn_y=%.1f weather_end=%.1f" % [btn_rect.position.y, weather_rect.end.y])
		check(not btn_rect.intersects(weather_rect), "LedgerToggleButton avoids WeatherForecastLabel at %s" % vp_tag, "btn=%s weather=%s" % [str(btn_rect), str(weather_rect)])
	var bp_btn: Control = game._hud.get_build_tab_button("special") as Control
	if bp_btn != null and bp_btn.is_visible_in_tree():
		check(not btn_rect.intersects(bp_btn.get_global_rect()), "LedgerToggleButton avoids BuildTabSpecial at %s" % vp_tag, "btn=%s bp=%s" % [str(btn_rect), str(bp_btn.get_global_rect())])
	var readout := game._hud.get_node_or_null("ShipReadout") as Control
	if readout != null and readout.is_visible_in_tree():
		check(not btn_rect.intersects(readout.get_global_rect()), "LedgerToggleButton avoids ShipReadout at %s" % vp_tag, "btn=%s readout=%s" % [str(btn_rect), str(readout.get_global_rect())])
	var toolbar: Control = game._hud.get("_toolbar_row") as Control
	if toolbar != null and toolbar.is_visible_in_tree():
		check(not btn_rect.intersects(toolbar.get_global_rect()), "LedgerToggleButton avoids bottom toolbar at %s" % vp_tag, "btn=%s bar=%s" % [str(btn_rect), str(toolbar.get_global_rect())])


func _test_prep_page_synergies_match_system() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := preload("res://scenes/m2_sandbox.tscn").instantiate()
	game.show_navigation = true
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	var nav: CanvasLayer = game.session._navigation
	check(nav != null, "navigation overlay initialized when show_navigation=true")
	if nav == null:
		game.free()
		return
	var new_btn := nav.find_child("NewVoyage", true, false) as Button
	check(new_btn != null, "found NewVoyage button on cover")
	if new_btn == null:
		game.free()
		return
	new_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	var registry: CrewCardRegistry = game._crew.get_registry()
	var syn: SynergySystem = game._crew.synergies
	var cards: Array = registry.get_playable_captain_cards()
	check(cards.size() == Baseline.count("crews"), "prep page checks all 35 playable captains", "actual=%d" % cards.size())
	check(nav._captain_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and nav._captain_scroll.vertical_scroll_mode in [ScrollContainer.SCROLL_MODE_AUTO, ScrollContainer.SCROLL_MODE_SHOW_ALWAYS, ScrollContainer.SCROLL_MODE_RESERVE]
		and nav._captain_options.columns == 7,
		"1280x720 captain grid uses 7 columns with vertical scroll enabled",
		"cols=%d hmode=%d vmode=%d content=%.1f scroll=%.1f" % [nav._captain_options.columns, nav._captain_scroll.horizontal_scroll_mode, nav._captain_scroll.vertical_scroll_mode, nav._captain_options.get_combined_minimum_size().y, nav._captain_scroll.size.y])

	var mismatch_count: int = 0
	var reisen_ok: bool = false
	var youmu_ok: bool = false
	for card: Dictionary in cards:
		var cid: StringName = card.id
		var expected: PackedStringArray = syn.synergy_names_for_card(card)
		var expected_text: String = " · ".join(expected) if not expected.is_empty() else "无"
		var btn := nav.find_child("Captain_" + String(cid), true, false) as Button
		if btn == null:
			mismatch_count += 1
			print("MISSING CAPTAIN BUTTON: ", cid)
			continue
		var name_lbl := btn.find_child("NameLabel", true, false) as Label
		var face_ok: bool = btn.text.is_empty() and name_lbl != null and name_lbl.text == str(card.name)
		var tooltip_ok: bool = true
		for exp_name: String in expected:
			if not btn.tooltip_text.contains(exp_name):
				tooltip_ok = false
				print("MISSING SYNERGY IN TOOLTIP ", cid, ": ", exp_name)
		nav._choose_captain(cid)
		var preview_text: String = nav._preview_label.get_parsed_text()
		var preview_ok: bool = preview_text.contains("羁绊：" + expected_text)
		if not preview_ok:
			print("PREVIEW MISMATCH ", cid, " expected=", expected_text, " actual=", preview_text)
		if not face_ok or not tooltip_ok or not preview_ok:
			mismatch_count += 1
		if cid == &"reisen":
			reisen_ok = face_ok and btn.tooltip_text.contains("刀与枪") and preview_text.contains("刀与枪")
		elif cid == &"youmu":
			youmu_ok = face_ok and btn.tooltip_text.contains("刀与枪") and preview_text.contains("刀与枪")

	check(mismatch_count == 0, "all 21 captain cards show name only, tooltip and preview match SynergySystem", "mismatches=%d" % mismatch_count)
	check(reisen_ok, "reisen tooltip and preview include 刀与枪")
	check(youmu_ok, "youmu tooltip and preview include 刀与枪")
	game.free()


func _test_synergy_tooltip_ladder() -> void:
	var registry := CrewCardRegistry.new()
	registry.load_from_file()
	var sys := SynergySystem.new()
	sys.load_cards()
	var cfg := ConfigLoader.load_dict("res://data/m2_config.json")
	var grid := GridModel.from_config(cfg)
	var ops := M2DeckOps.new()
	ops.setup(grid, cfg)
	var flood := FloodSystem.new()
	flood.setup(grid, ops)
	var view := SynergyBadges.new()
	add_child(view)

	sys.rebuild(registry, [&"reimu", &"marisa"], flood, null, false)
	view.refresh(sys.badges, 600.0)
	var lbl_multi := view.get_node_or_null("SynergyBadge_tag_playable_cast") as Label
	var lbl_pair := view.get_node_or_null("SynergyBadge_pair_reimari") as Label
	var lbl_scarlet := view.get_node_or_null("SynergyBadge_tag_scarlet_mist") as Label
	check(lbl_multi != null and lbl_multi.tooltip_text.contains("2 / 3 / 4 人（满档 4 人）"), "3-tier tooltip ladder", lbl_multi.tooltip_text if lbl_multi else "null")
	check(lbl_scarlet != null and lbl_scarlet.tooltip_text.contains("2 / 3 人（满档 3 人）"), "2-tier tooltip ladder", lbl_scarlet.tooltip_text if lbl_scarlet else "null")
	check(lbl_pair != null and lbl_pair.tooltip_text.contains("2 人（满档 2 人）"), "1-tier tooltip ladder", lbl_pair.tooltip_text if lbl_pair else "null")

	sys.clear_effects()
	remove_child(view)
	view.free()

func _test_baton21b_ledger_compound() -> void:
	var g: Node = preload("res://scenes/m2_sandbox.tscn").instantiate()
	g.launch_seed = 10_210
	g.artwork_gallery_path = OS.get_temp_dir().path_join("b21b_led_gal_%d.json" % OS.get_process_id())
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g._cycle.day_index = 12
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._sync_voyage()
	g._weather.draw_forecast(12)
	g._weather.override_forecast_pair(&"rogue_wave", &"thunderstorm")
	var ledger = g.get("_ledger")
	var day_rows: Array = ledger._collect_rows()
	var day18 := ""
	for r: Dictionary in day_rows:
		if int(r.get("index", 0)) == 18:
			day18 = str(r.get("value", ""))
	g._cycle.force_next_phase()
	ledger.refresh_now()
	var rows: Array = ledger.get_cached_rows()
	var groups := {}
	var r1 := {}
	var r18 := {}
	var all_txt := ""
	for r: Dictionary in rows:
		groups[str(r.get("group", ""))] = true
		if int(r.get("index", 0)) == 1:
			r1 = r
		elif int(r.get("index", 0)) == 18:
			r18 = r
		all_txt += "%s %s %s\n" % [str(r.get("name", "")), str(r.get("value", "")), str(r.get("detail", ""))]
	var na: String = str(g._weather.get_registry().get_card(&"rogue_wave").name)
	var nb: String = str(g._weather.get_registry().get_card(&"thunderstorm").name)
	check(rows.size() == 28 and groups.size() == 7, "21b ledger keeps 7 groups and 28 rows")
	check(not str(r1.get("detail", "")).contains("clamp("), "21b row 1 detail has no clamp residue")
	check(day18.contains(na) and day18.contains(nb), "21b row 18 day forecast shows both compound card names")
	check(str(r18.get("value", "")).contains(na) and str(r18.get("value", "")).contains(nb) and str(r18.get("value", "")).contains("列露天") and str(r18.get("value", "")).contains("%.2f" % g._flood.get_exposed_roof_rain_vol_per_sec()), "21b row 18 active thunder secondary rain matches API")
	check(not all_txt.to_lower().contains("vol") and not all_txt.contains("inflow_factor") and not all_txt.contains("MULT") and not all_txt.contains("ADD") and not all_txt.contains("OVERRIDE") and not all_txt.contains("ERR_"), "21b ledger text zero forbidden tokens")
	g.free()
