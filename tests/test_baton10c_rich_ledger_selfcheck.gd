extends Node
## 第 10C 棒专项无头自检：
## 1. UkiyoRichLabel R0-R13 全部规则代表用例 + BBCode 标签闭合合法性校验（dark 与 washi 双配色）；
## 2. 遍历实库全部含 "[需" 的 34 条 event effect_hint：可见内容完整无丢字、无未转义标签；
## 3. 遍历 224 条事件剧情正文展示路径：确认 EventBodyLabel 为纯 Label 且正文未经 BBCode 上色器改写；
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
	check(hints.size() == 34, "found exact 34 event effect_hints with [需", "actual=%d" % hints.size())
	var bad: int = 0
	for h: String in hints:
		var bb: String = UkiyoRichLabel.format_semantic_bbcode(h, &"dark")
		if not UkiyoRichLabel.validate_bbcode_tags(bb) or UkiyoRichLabel.to_visible_text(bb) != h:
			bad += 1
			print("BAD HINT: ", h, " => ", bb)
	check(bad == 0, "all 34 [需...] hints preserve visible text with valid BBCode", "bad=%d" % bad)
	check(bodies.size() == 224, "found exact 224 event bodies", "actual=%d" % bodies.size())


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
	var checked_bodies: int = 0
	var recruit_suffix_count: int = 0
	for entry: Dictionary in all_cards:
		var expected_body: String = str(entry.get("body", ""))
		events.trigger_card(entry.id, {})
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
		events.close_modal_without_option()
	check(checked_bodies == all_cards.size() and all_cards.size() == 224, "all 224 event bodies untouched by BBCode", "checked=%d total=%d recruit_suffix=%d" % [checked_bodies, all_cards.size(), recruit_suffix_count])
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

	var vp1280 := get_viewport().get_visible_rect()
	check(vp1280.encloses(ledger.get_panel().get_global_rect()), "ledger fits 1280x720", str(ledger.get_panel().get_global_rect()))

	get_window().size = Vector2i(768, 640)
	await get_tree().process_frame
	await get_tree().process_frame
	ledger._layout_panel()
	var vp768 := get_viewport().get_visible_rect()
	check(vp768.encloses(ledger.get_panel().get_global_rect()), "ledger fits 768x640", str(ledger.get_panel().get_global_rect()))

	# Esc 收起
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	ledger._unhandled_input(esc)
	check(not ledger.is_expanded() and not ledger.get_panel().visible, "Esc collapses HudLedger")

	stack.remove_source(&"test_guardrail")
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
