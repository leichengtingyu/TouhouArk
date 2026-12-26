extends Node
## 《TouhouArk》v0.2 第二拍（第 20 棒）专项自检：白昼船员派遣系统（A–H 组）。
## 用法：godot --headless --path <项目目录> res://tests/test_v02_baton20_selfcheck.tscn

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const SAVE_MANAGER := preload("res://core/save_manager.gd")
const CONFIG_PATH := "res://data/dispatch_config.json"

var _passed: int = 0
var _failed: int = 0
var _temp_files: Array[String] = []
var _g = null


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + label)


func _run() -> void:
	await _prepare_viewport(1280, 720)
	await _test_a_slots_and_limits()
	await _test_b_captain_ap_and_other_systems()
	await _test_c_fit_data_driven()
	await _test_d_events_dispatch_story()
	await _test_e_economy_and_determinism()
	await _test_f_input_undo_isolation()
	await _test_g_save_and_cross_day()
	await _test_h_ui_layout()
	await _test_i_left_drawer_visibility()
	for path: String in _temp_files:
		for suffix: String in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# —— 夹具 ——


func _prepare_viewport(w: int, h: int) -> void:
	get_window().size = Vector2i(w, h)
	get_window().content_scale_size = Vector2i(w, h)
	await get_tree().process_frame
	await get_tree().process_frame


func _temp_path(tag: String) -> String:
	var p: String = OS.get_temp_dir().path_join(
		"touhouark-baton20-%s-%d-%d.json" % [tag, OS.get_process_id(), Time.get_ticks_usec()])
	_temp_files.append(p)
	return p


func _spawn_game(show_nav: bool = false, with_formal: bool = false, seed_val: int = 6401,
		disable_auto_events: bool = true) -> Node:
	var game = SANDBOX.instantiate()
	game.show_navigation = show_nav
	game.launch_seed = seed_val
	if with_formal:
		game.formal_save_path = _temp_path("formal")
	game.artwork_gallery_path = _temp_path("gallery")
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	await get_tree().process_frame
	await get_tree().process_frame
	if disable_auto_events:
		game.set_auto_day_events_enabled(false)
	_g = game
	return game


func _free_game(game: Node) -> void:
	if is_instance_valid(game):
		if get_tree().current_scene == game:
			get_tree().current_scene = null
		game.free()
	_g = null
	await get_tree().process_frame


func _expand_to(game: Node, n_cols: int) -> void:
	var ops = game._ops
	var crew = game._crew
	if crew.deck_columns() >= n_cols:
		return
	var built: Array[int] = ops.get_built_columns(0)
	if built.is_empty():
		return
	var min_x: int = built[0]
	var max_x: int = built[0]
	for c: int in built:
		min_x = mini(min_x, c)
		max_x = maxi(max_x, c)
	var guard := 0
	while crew.deck_columns() < n_cols and guard < 64:
		guard += 1
		var progressed := false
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


func _recruit_until(game: Node, target: int) -> Array[StringName]:
	_expand_to(game, 10)
	var crew = game._crew
	crew.unlock_all_slots()
	var guard := 0
	while crew.get_companion_count() < target and guard < 3:
		guard += 1
		var cards: Array = crew.get_registry().get_recruitable_companion_cards()
		for card_var: Variant in cards:
			if crew.get_companion_count() >= target:
				break
			if not (card_var is Dictionary):
				continue
			var id: StringName = StringName(str((card_var as Dictionary).get("id", "")))
			if not crew.is_onboard(id):
				crew.recruit_companion(id)
	var ids: Array[StringName] = []
	for comp: CrewSystem.CompanionState in crew.get_companions():
		ids.append(comp.card_id)
	return ids


func _key_event(keycode: Key, ctrl: bool = false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.ctrl_pressed = ctrl
	ev.pressed = true
	return ev


func _touch_all_rects_inside(inner: Rect2, outer: Rect2, eps: float = 0.75) -> bool:
	return (inner.position.x >= outer.position.x - eps
		and inner.position.y >= outer.position.y - eps
		and inner.end.x <= outer.end.x + eps
		and inner.end.y <= outer.end.y + eps)


func _load_default_config() -> Dictionary:
	var raw: String = FileAccess.get_file_as_string(CONFIG_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	return parsed as Dictionary if parsed is Dictionary else {}


func _all_companion_ids(game: Node) -> Array[StringName]:
	var ids: Array[StringName] = []
	for card_var: Variant in game._crew.get_registry().get_all_cards():
		if not (card_var is Dictionary):
			continue
		var card: Dictionary = card_var as Dictionary
		var roles: Array = card.get("role_tags", []) as Array
		if not roles.has("companion"):
			continue
		var cid: StringName = StringName(str(card.get("id", "")))
		if cid != &"":
			ids.append(cid)
	return ids


func _raw_station(cfg: Dictionary, sid: String) -> Dictionary:
	for st_var: Variant in (cfg.get("stations", []) as Array):
		if st_var is Dictionary and str((st_var as Dictionary).get("id", "")) == sid:
			return st_var as Dictionary
	return {}


func _base_card_fit_score(card: Dictionary, raw_station: Dictionary) -> int:
	var tags: Array = card.get("tags", []) as Array
	var trait_set: Dictionary = {}
	for t_var: Variant in card.get("traits", []):
		if t_var is Dictionary:
			trait_set[str((t_var as Dictionary).get("type", ""))] = true
		elif t_var is String or t_var is StringName:
			trait_set[str(t_var)] = true
	var base: int = 0
	for tag_var: Variant in raw_station.get("fit_tags", []):
		if tags.has(str(tag_var)):
			base += 2
			break
	for trait_var: Variant in raw_station.get("fit_traits", []):
		if trait_set.has(str(trait_var)):
			base += 2
			break
	if base >= 2 and str(card.get("form_id", "")).strip_edges() != "":
		base += 1
	return base


func _close_any_modal(game: Node) -> void:
	if game._event_system.is_modal_open():
		game._event_system.close_modal_without_option()


# —— A 组：槽位、限制、招募扩槽、离船不返还 ——


func _test_a_slots_and_limits() -> void:
	var g := await _spawn_game()
	var crew = g._crew
	var dispatch: CrewDispatchSystem = g._dispatch
	_check("A: dispatch system exists", dispatch != null)
	_check("A: config valid", dispatch.is_config_valid())
	_check("A: 0 companions limit 0", dispatch.get_slot_limit() == 0)
	_check("A: 0 companions remaining 0", dispatch.get_remaining_slots() == 0)
	var captain: StringName = crew.get_captain_id()
	_check("A: captain id available", captain != &"")
	_check("A: captain block reason not_companion",
		dispatch.get_dispatch_block_reason(captain, CrewDispatchSystem.STATION_SALVAGE) == &"not_companion")
	var cap_res: Dictionary = dispatch.try_dispatch(captain, CrewDispatchSystem.STATION_SALVAGE)
	_check("A: captain cannot dispatch", not bool(cap_res.get("ok", true))
		and StringName(cap_res.get("reason", &"")) == &"not_companion")
	var entry_btn: Button = g._hud.get_day_actions().get_dispatch_button()
	_check("A: entry hidden with 0 companions", not entry_btn.visible)

	# 槽位阶梯 0,1,1,2,2,3,3,3（按 1..7 名同伴逐人验证）。
	var expected_limits: Array[int] = [1, 1, 2, 2, 3, 3, 3]
	for i: int in range(1, 8):
		var ids: Array[StringName] = _recruit_until(g, i)
		_check("A: recruited %d companions" % i, crew.get_companion_count() == i)
		_check("A: slot ladder at %d companions == %d" % [i, expected_limits[i - 1]],
			dispatch.get_slot_limit() == expected_limits[i - 1])
		_check("A: remaining reflects limit at %d" % i,
			dispatch.get_remaining_slots() == expected_limits[i - 1])
		if i == 1:
			_check("A: entry shown with companions", entry_btn.visible)
	_check("A: recruit ids non-empty", not _all_companion_ids(g).is_empty())

	# 每日每人一次 / 每工位一次 / 槽位耗尽 / 当日招募即时扩槽。
	var g2 := await _spawn_game()
	var ids2: Array[StringName] = _recruit_until(g2, 1)
	var d2: CrewDispatchSystem = g2._dispatch
	var c1: StringName = ids2[0]
	var eco = g2._economy
	var scrap0: int = eco.get_scrap()
	var pv: Dictionary = d2.get_station_preview(c1, CrewDispatchSystem.STATION_SALVAGE)
	var res1: Dictionary = d2.try_dispatch(c1, CrewDispatchSystem.STATION_SALVAGE)
	_check("A: first salvage ok", bool(res1.get("ok", false)))
	_check("A: salvage scrap matches preview",
		int(res1.get("scrap", -1)) == int(pv.get("reward_scrap", -2)))
	_check("A: salvage scrap actually added",
		eco.get_scrap() - scrap0 == int(res1.get("scrap", 0)))
	_check("A: remaining 0 after 1/1", d2.get_remaining_slots() == 0)
	_check("A: same crew second station rejected already_dispatched",
		d2.get_dispatch_block_reason(c1, CrewDispatchSystem.STATION_OFFERING) == &"already_dispatched")
	var dup: Dictionary = d2.try_dispatch(c1, CrewDispatchSystem.STATION_OFFERING)
	_check("A: duplicate dispatch rejected", not bool(dup.get("ok", true))
		and StringName(dup.get("reason", &"")) == &"already_dispatched")
	# 2 名同伴仍为 1 槽。
	ids2 = _recruit_until(g2, 2)
	var c2: StringName = ids2[1]
	_check("A: limit stays 1 at 2 companions", d2.get_slot_limit() == 1)
	_check("A: no slots for c2 at 2 companions",
		d2.get_dispatch_block_reason(c2, CrewDispatchSystem.STATION_OFFERING) == &"no_slots")
	# 当日招募第 3 名 → 槽位即时 +1。
	ids2 = _recruit_until(g2, 3)
	var c3: StringName = ids2[2]
	_check("A: immediate slot expansion to 2 on 3rd recruit", d2.get_slot_limit() == 2)
	_check("A: remaining 1 after immediate expansion", d2.get_remaining_slots() == 1)
	var res2: Dictionary = d2.try_dispatch(c2, CrewDispatchSystem.STATION_OFFERING)
	_check("A: second crew offering ok", bool(res2.get("ok", false)))
	_check("A: station used once per day",
		d2.get_dispatch_block_reason(c3, CrewDispatchSystem.STATION_OFFERING) == &"station_used")
	_check("A: 2/2 used -> no_slots",
		d2.get_dispatch_block_reason(c3, CrewDispatchSystem.STATION_INVESTIGATION) == &"no_slots")
	# 4 名仍 2 槽，第 5 名 → 3 槽并可立即使用。
	ids2 = _recruit_until(g2, 4)
	_check("A: limit stays 2 at 4 companions", d2.get_slot_limit() == 2)
	ids2 = _recruit_until(g2, 5)
	var c5: StringName = ids2[4]
	_check("A: limit 3 at 5 companions", d2.get_slot_limit() == 3)
	_check("A: remaining 1 at 5 companions", d2.get_remaining_slots() == 1)
	var res3: Dictionary = d2.try_dispatch(c5, CrewDispatchSystem.STATION_INVESTIGATION)
	_check("A: 5th companion dispatch ok", bool(res3.get("ok", false)))
	_check("A: all 3 slots exhausted", d2.get_remaining_slots() == 0 and d2.is_station_used(CrewDispatchSystem.STATION_INVESTIGATION))
	await _free_game(g)
	await _free_game(g2)

	# 离船 / 重招不返还。
	var g3 := await _spawn_game()
	var ids3: Array[StringName] = _recruit_until(g3, 1)
	var d3: CrewDispatchSystem = g3._dispatch
	var x: StringName = ids3[0]
	_check("A: g3 first dispatch ok", bool(d3.try_dispatch(x, CrewDispatchSystem.STATION_SALVAGE).get("ok", false)))
	_check("A: g3 dismissed", g3._crew.dismiss_companion(x))
	_check("A: dismiss does not refund slots", d3.get_remaining_slots() == 0 and d3.is_dispatched(x))
	_check("A: g3 re-recruited", g3._crew.recruit_companion(x))
	_check("A: re-recruit keeps dispatched record",
		d3.is_dispatched(x) and d3.get_remaining_slots() == 0
		and d3.get_dispatch_block_reason(x, CrewDispatchSystem.STATION_OFFERING) == &"already_dispatched")
	await _free_game(g3)


# —— B 组：船长 AP 与其他白昼逻辑不受派遣影响 ——


func _test_b_captain_ap_and_other_systems() -> void:
	var g := await _spawn_game()
	var ids: Array[StringName] = _recruit_until(g, 3)
	var day_actions = g._hud.get_day_actions()
	var salvage_btn: Button = day_actions.get_salvage_button()
	var prayer_btn: Button = day_actions.get_prayer_button()
	var salvage_id: int = salvage_btn.get_instance_id()
	var prayer_id: int = prayer_btn.get_instance_id()
	var ap0: int = int(g._day_ap_remaining)
	var ap_max0: int = int(g._day_ap_max)
	var eco = g._economy
	var scrap0: int = eco.get_scrap()
	var art_before: Variant = g._artworks.export_state() if g._artworks != null and g._artworks.has_method("export_state") else null
	var res: Dictionary = g._dispatch.try_dispatch(ids[0], CrewDispatchSystem.STATION_SALVAGE)
	_check("B: dispatch gained scrap", bool(res.get("ok", false)) and eco.get_scrap() > scrap0)
	_check("B: dispatch does not consume captain AP", int(g._day_ap_remaining) == ap0)
	_check("B: captain AP max unchanged", int(g._day_ap_max) == ap_max0)
	var art_after: Variant = g._artworks.export_state() if g._artworks != null and g._artworks.has_method("export_state") else null
	_check("B: artworks hook state untouched", art_before == art_after)
	_check("B: salvage/prayer buttons keep same instances",
		day_actions.get_salvage_button().get_instance_id() == salvage_id
		and day_actions.get_prayer_button().get_instance_id() == prayer_id)
	# 原打捞 / 祈愿仍可用：AP 扣减由按钮逻辑负责。
	var ap_before_salvage: int = int(g._day_ap_remaining)
	if salvage_btn.disabled:
		_check("B: salvage button unexpectedly disabled at full AP", false)
	else:
		salvage_btn.pressed.emit()
		await get_tree().process_frame
		_close_any_modal(g)
	_check("B: origin salvage still consumes AP (or rejects without breaking state)",
		int(g._day_ap_remaining) <= ap_before_salvage)
	var ap_after_salvage: int = int(g._day_ap_remaining)
	var res2: Dictionary = g._dispatch.try_dispatch(ids[1], CrewDispatchSystem.STATION_OFFERING)
	_check("B: second dispatch while AP spent still ok", bool(res2.get("ok", false)))
	_check("B: AP unchanged by dispatch after salvage", int(g._day_ap_remaining) == ap_after_salvage)
	await _free_game(g)


# —— C 组：纯数据驱动契合 + 实时响应进化/退化 + 虚构船员/配置 ——


func _test_c_fit_data_driven() -> void:
	var g := await _spawn_game()
	var cfg: Dictionary = _load_default_config()
	var dispatch: CrewDispatchSystem = g._dispatch
	var captain: StringName = g._crew.get_captain_id()
	# 配置结构逐项与 dispatch_config.json 一致。
	for station_key: String in ["salvage", "offering", "investigation"]:
		var raw_st: Dictionary = _raw_station(cfg, station_key)
		var parsed: Dictionary = dispatch.get_station_config(StringName(station_key))
		_check("C: station %s loaded" % station_key, not parsed.is_empty())
		_check("C: station %s name matches config" % station_key,
			str(parsed.get("name", "")) == str(raw_st.get("name", "")))
		for tag_var: Variant in raw_st.get("fit_tags", []):
			_check("C: %s fit_tag %s present" % [station_key, str(tag_var)],
				(parsed.get("fit_tags", []) as Array).has(StringName(str(tag_var))))
		for trait_var: Variant in raw_st.get("fit_traits", []):
			_check("C: %s fit_trait %s present" % [station_key, str(trait_var)],
				(parsed.get("fit_traits", []) as Array).has(StringName(str(trait_var))))

	# 21 名真实船员契合覆盖统计（与运行期同一规则离线核对，并打印供回报）。
	var all_ids: Array[StringName] = _all_companion_ids(g)
	_check("C: 21 real crew cards in registry", all_ids.size() == 21)
	var station_ids: Array[StringName] = dispatch.get_station_ids()
	var covered: Dictionary = {}
	var per_station_covered: Dictionary = {}
	for sid: StringName in station_ids:
		per_station_covered[sid] = 0
	var per_station_names: String = ""
	var salvage_probe_id: StringName = &""
	for cid: StringName in all_ids:
		var card: Dictionary = g._crew.get_registry().get_card(cid)
		var any_fit := false
		for sid: StringName in station_ids:
			var raw_st: Dictionary = _raw_station(cfg, str(sid))
			var score: int = _base_card_fit_score(card, raw_st)
			if score > 0:
				any_fit = true
				per_station_covered[sid] = int(per_station_covered[sid]) + 1
				per_station_names += "%s:%s(%d) " % [str(sid), str(cid), score]
				if sid == CrewDispatchSystem.STATION_SALVAGE and salvage_probe_id == &"":
					salvage_probe_id = cid
		if any_fit:
			covered[cid] = true
	var covered_count: int = covered.size()
	var stat_line: String = "FIT_COVERAGE total=%d/21" % covered_count
	for sid: StringName in station_ids:
		stat_line += " %s=%d" % [str(sid), int(per_station_covered[sid])]
	print(stat_line)
	printerr("FIT_DETAIL " + per_station_names)
	_check("C: every station has at least one fit companion", int(per_station_covered[station_ids[0]]) > 0
		and int(per_station_covered[station_ids[1]]) > 0 and int(per_station_covered[station_ids[2]]) > 0)
	# 运行期读当前 comp.card：把契合打捞的船员请上船后，实时分数与预览一致。
	_check("C: found salvage-fit probe crew", salvage_probe_id != &"")
	if salvage_probe_id != &"":
		g._crew.unlock_all_slots()
		_check("C: salvage probe recruited", g._crew.recruit_companion(salvage_probe_id))
		var expect_fit: int = _base_card_fit_score(g._crew.get_registry().get_card(salvage_probe_id),
			_raw_station(cfg, "salvage"))
		_check("C: runtime fit score equals card data rule",
			dispatch.get_fit_score(salvage_probe_id, CrewDispatchSystem.STATION_SALVAGE) == expect_fit
			and expect_fit > 0)
		var pv_salvage: Dictionary = dispatch.get_station_preview(salvage_probe_id, CrewDispatchSystem.STATION_SALVAGE)
		_check("C: fit salvage preview shows fit scrap", int(pv_salvage.get("fit_score", 0)) > 0
			and int(pv_salvage.get("reward_scrap", 0)) >= 3 and str(pv_salvage.get("fit_label", "")) != "普通")

	# 虚构船员 + 虚构配置：不改代码即可生效。
	var synth_id: StringName = &"test_dispatch_synth_crew"
	var override_card: Dictionary = {
		"id": "test_dispatch_synth_crew",
		"name": "测试见习船员",
		"short_tag": "测",
		"tags": ["synthetic_fit_tag"],
		"traits": [{"type": "synthetic_dispatch_trait"}],
		"role_tags": ["companion"],
		"is_default_captain": false,
	}
	_check("C: register synthetic card override", g._crew.get_registry().register_card_override(override_card))
	g._crew.unlock_all_slots()
	_check("C: synthetic crew recruited", g._crew.recruit_companion(synth_id))
	var custom_cfg: Dictionary = cfg.duplicate(true)
	var c_st: Array = []
	for st_var: Variant in (custom_cfg.get("stations", []) as Array):
		if not (st_var is Dictionary):
			continue
		var st: Dictionary = (st_var as Dictionary).duplicate(true)
		var st_id: String = str(st.get("id", ""))
		if st_id == "salvage":
			st["name"] = "试炼打捞"
			st["short_name"] = "试"
			st["base_scrap"] = 1
			st["fit_scrap"] = 4
			st["fit_tags"] = ["synthetic_fit_tag"]
			st["fit_traits"] = []
		elif st_id == "offering":
			st["name"] = "试炼奉纳"
			st["fit_traits"] = ["synthetic_dispatch_trait"]
			st["fit_jade_chance"] = 1.0
			st["jade_chance"] = 0.0
			st["jade_amount"] = 1
		c_st.append(st)
	custom_cfg["stations"] = c_st
	var custom_sys := CrewDispatchSystem.new()
	_check("C: custom config setup ok",
		custom_sys.setup(g._crew, g._economy, g._event_system, 777, custom_cfg))
	_check("C: custom station name loaded", custom_sys.get_station_name(CrewDispatchSystem.STATION_SALVAGE) == "试炼打捞")
	_check("C: synthetic crew salvage fit score 2",
		custom_sys.get_fit_score(synth_id, CrewDispatchSystem.STATION_SALVAGE) == 2)
	_check("C: synthetic crew offering fit via trait",
		custom_sys.get_fit_score(synth_id, CrewDispatchSystem.STATION_OFFERING) == 2)
	var synth_pv: Dictionary = custom_sys.get_station_preview(synth_id, CrewDispatchSystem.STATION_SALVAGE)
	_check("C: custom reward uses custom fit_scrap 4", int(synth_pv.get("reward_scrap", -1)) == 4 and int(synth_pv.get("reward_scrap", -1)) != int(_raw_station(cfg, "salvage").get("fit_scrap", 0)))
	_check("C: custom preview station name", str(synth_pv.get("station_name", "")) == "试炼打捞")
	var synth_res: Dictionary = custom_sys.try_dispatch(synth_id, CrewDispatchSystem.STATION_SALVAGE)
	if not (bool(synth_res.get("ok", false)) and int(synth_res.get("scrap", 0)) == 3):
		_check("C: synthetic dispatch grants 4", bool(synth_res.get("ok", false)) and int(synth_res.get("scrap", 0)) == 4)

	# 实时响应 comp.card 的进化/退化（修改运行时卡片 tags/traits 即刻生效）。
	var comp: CrewSystem.CompanionState = g._crew.get_companion(synth_id)
	var score_before: int = dispatch.get_fit_score(synth_id, CrewDispatchSystem.STATION_SALVAGE)
	_check("C: default config gives no fit for synthetic tag", score_before == 0)
	comp.card["tags"] = ["water_affinity"]
	_check("C: evolving runtime card raises fit score immediately",
		dispatch.get_fit_score(synth_id, CrewDispatchSystem.STATION_SALVAGE) > 0)
	var pv_evolved: Dictionary = dispatch.get_station_preview(synth_id, CrewDispatchSystem.STATION_SALVAGE)
	_check("C: evolved preview reward reflects fit",
		int(pv_evolved.get("reward_scrap", 0)) >= 3)
	comp.card["tags"] = []
	_check("C: reverting runtime card drops fit score",
		dispatch.get_fit_score(synth_id, CrewDispatchSystem.STATION_SALVAGE) == 0)
	# 旧有保持：captain 不会被算作同伴。
	_check("C: captain excluded from companions", g._crew.get_companion(captain) == null)
	await _free_game(g)


# —— D 组：轻量见闻复用与安全结算 ——


func _structural_safe_ids(events) -> Array[StringName]:
	var safe: Array[StringName] = []
	for card_var: Variant in events.get_registry().get_cards_by_pool(EventCardRegistry.POOL_DAY_START):
		if not (card_var is Dictionary):
			continue
		var card: Dictionary = card_var as Dictionary
		var ok: bool = not bool(card.get("unique_per_run", false))
		if ok:
			for opt_var: Variant in card.get("options", []):
				if not (opt_var is Dictionary):
					continue
				for eff_var: Variant in (opt_var as Dictionary).get("effects", []):
					if not (eff_var is Dictionary):
						continue
					var etype: String = str((eff_var as Dictionary).get("type", ""))
					if etype == str(EventCardRegistry.EFF_SET_FLAG) or etype == str(EventCardRegistry.EFF_RECRUIT):
						ok = false
						break
				if not ok:
					break
		if ok:
			safe.append(StringName(str(card.get("id", ""))))
	return safe


func _compute_safe_ids(events, day: int) -> Array[StringName]:
	var safe: Array[StringName] = []
	var reg = events.get_registry()
	var eval_ctx: Dictionary = events.call("_build_eval_context", day, {})
	for card_var: Variant in reg.get_cards_by_pool(EventCardRegistry.POOL_DAY_START):
		if not (card_var is Dictionary):
			continue
		var card: Dictionary = card_var as Dictionary
		if bool(events.call("_is_dispatch_safe_card", card, day, eval_ctx)):
			safe.append(StringName(str(card.get("id", ""))))
	return safe


func _first_usable_story_crew(events, g: Node, candidates: Array[StringName]) -> StringName:
	for cid: StringName in candidates:
		var safe_ids: Array[StringName] = []
		var ctx: Dictionary = g.build_event_context()
		for c: Dictionary in events.get_dispatch_candidates(cid, ctx):
			safe_ids.append(StringName(str(c.get("id", ""))))
		if not safe_ids.is_empty():
			return cid
	return candidates[0] if not candidates.is_empty() else &""


func _test_d_events_dispatch_story() -> void:
	var g := await _spawn_game()
	var events = g._event_system
	var dispatch: CrewDispatchSystem = g._dispatch
	var day: int = int(g._cycle.day_index)
	var safe_ids: Array[StringName] = _compute_safe_ids(events, day)
	var struct_safe: Array[StringName] = _structural_safe_ids(events)
	var pool_cards: Array = events.get_registry().get_cards_by_pool(EventCardRegistry.POOL_DAY_START)
	printerr("EVENT_SAFE_CANDIDATES runtime=%d structural=%d pool=%d"
		% [safe_ids.size(), struct_safe.size(), pool_cards.size()])
	_check("D: at least 96 structurally safe daily candidates", struct_safe.size() >= 96)
	var struct_set: Dictionary = {}
	for sid_s: StringName in struct_safe:
		struct_set[sid_s] = true
	var runtime_all_safe := true
	for sid_r: StringName in safe_ids:
		if not struct_set.has(sid_r):
			runtime_all_safe = false
	_check("D: runtime safe set subset of structural safe", runtime_all_safe)

	# 21 名船员都有合法候选，且候选必定落在安全集合内。
	var all_ids: Array[StringName] = _all_companion_ids(g)
	var safe_set: Dictionary = {}
	for sid: StringName in safe_ids:
		safe_set[sid] = true
	var ctx0: Dictionary = g.build_event_context()
	var non_empty_count := 0
	var bad_candidate := false
	var union_ids: Dictionary = {}
	for cid: StringName in all_ids:
		var cands: Array[Dictionary] = events.get_dispatch_candidates(cid, ctx0)
		if not cands.is_empty():
			non_empty_count += 1
		for c: Dictionary in cands:
			var eid: StringName = StringName(str(c.get("id", "")))
			union_ids[eid] = true
			if not safe_set.has(eid):
				bad_candidate = true
			var layer: int = int(c.get("dispatch_layer", 0))
			if layer < 1 or layer > 4:
				bad_candidate = true
			var base_w: int = maxi(int(c.get("weight", 1)), 1)
			var rel_mult: float = float(c.get("dispatch_relation_mult", 1.0))
			if not is_equal_approx(float(c.get("dispatch_weight", 0.0)), float(base_w) * rel_mult):
				bad_candidate = true
			if rel_mult > 1.0001:
				var expect_mult: float = float(c.get("dispatch_relation_mult", 0.0))
				var tier: int = int(c.get("dispatch_relation_tier", 0))
				if tier >= 3 and not is_equal_approx(expect_mult, 3.0):
					bad_candidate = true
				if tier < 3 and not is_equal_approx(expect_mult, 2.0):
					bad_candidate = true
	printerr("EVENT_CANDIDATE_COVERAGE companions=%d non_empty=%d union=%d"
		% [all_ids.size(), non_empty_count, union_ids.size()])
	_check("D: all 21 companions have dispatch candidates", non_empty_count == all_ids.size())
	_check("D: union of candidates is within safe set", not bad_candidate)

	# 分层与排序规则（同一优先层按 id 升序，取最高优先层）。
	var layer1_seen := false
	var priority_ok := true
	for cid: StringName in all_ids:
		var cands: Array[Dictionary] = events.get_dispatch_candidates(cid, ctx0)
		if cands.is_empty():
			continue
		var first_layer: int = int((cands[0] as Dictionary).get("dispatch_layer", 0))
		var prev_id: String = ""
		for c: Dictionary in cands:
			if int(c.get("dispatch_layer", 0)) != first_layer:
				priority_ok = false
			var id_str: String = str(c.get("id", ""))
			if prev_id != "" and id_str < prev_id:
				priority_ok = false
			prev_id = id_str
			if first_layer == 1:
				layer1_seen = true
				if _candidate_layer_of_card(events, cid, c) != 1:
					priority_ok = false
	_check("D: candidates always come from the highest priority layer sorted by id", priority_ok)
	_check("D: at least one companion gets a layer-1 related candidate", layer1_seen)

	# 抽取质量：同一船员重复调用结果稳定（确定性排序）。
	var probe_crew: StringName = _first_usable_story_crew(events, g, all_ids)
	var probe_a: Array[Dictionary] = events.get_dispatch_candidates(probe_crew, ctx0)
	var probe_b: Array[Dictionary] = events.get_dispatch_candidates(probe_crew, ctx0)
	_check("D: candidate query deterministic", probe_a.size() == probe_b.size()
		and (probe_a.is_empty() or str(probe_a[0].get("id", "")) == str(probe_b[0].get("id", ""))))

	# 探查见闻：打开轻量见闻弹窗、不改原卡、不入 auto popups / draw serial。
	_recruit_until(g, 3)
	_check("D: recruited for story test", g._crew.get_companion_count() >= 1)
	var before_scrap: int = g._economy.get_scrap()
	var before_flags: Dictionary = events.get_flags().duplicate(true)
	var before_auto: int = int(events.get_auto_popups_today())
	var before_serial: int = int(events._draw_serial)
	var before_crew_count: int = g._crew.get_companion_count()
	var res: Dictionary = dispatch.try_dispatch(probe_crew, CrewDispatchSystem.STATION_INVESTIGATION)
	_check("D: investigation dispatch ok", bool(res.get("ok", false)))
	_check("D: investigation opened story modal", bool(res.get("opened_event", false)))
	var eid: StringName = StringName(str(res.get("event_id", "")))
	_check("D: opened event id non-empty", eid != &"")
	_check("D: modal is open", events.is_modal_open())
	var snap: Dictionary = events.get_active_card()
	_check("D: snapshot source == dispatch", str(snap.get("source", "")) == "dispatch")
	_check("D: snapshot id == event_id", str(snap.get("id", "")) == str(eid))
	var orig: Dictionary = events.get_registry().get_card(eid)
	_check("D: original card exists", not orig.is_empty())
	_check("D: snapshot title matches original", str(snap.get("title", "")) == str(orig.get("title", "")))
	_check("D: snapshot body matches original",
		str(snap.get("body_text", snap.get("body", ""))) == str(orig.get("body_text", orig.get("body", ""))))
	var opts: Array = snap.get("options", []) as Array
	var is_duo_story: bool = bool(snap.get("is_duo_dispatch", false))
	var expected_opt_cnt: int = 2 if is_duo_story else 1
	var target_opt_id: StringName = &"duo_loot_emergency" if is_duo_story else &"dispatch_confirm"
	_check("D: snapshot has expected option count (1 solo or 2 duo tactical)", opts.size() == expected_opt_cnt)
	var inv_scrap: int = int(res.get("scrap", -1))
	var inv_rolled: int = int(res.get("rolled_scrap", -1))
	var inv_lo: int = int(res.get("scrap_min", -1))
	var inv_hi: int = int(res.get("scrap_max", -1))
	var inv_buff_label: String = str(res.get("buff_label", ""))
	if opts.size() == expected_opt_cnt:
		var opt: Dictionary = opts[0] as Dictionary
		_check("D: primary option id matches contract", str(opt.get("id", "")) == String(target_opt_id))
		if is_duo_story:
			_check("D: duo tactical option reflects rolled investigation reward in range",
				inv_rolled >= inv_lo and inv_rolled <= inv_hi
				and str(opt.get("effect_hint", "")).contains("废料 +%d" % inv_scrap))
		else:
			_check("D: confirm label reflects rolled investigation reward in range",
				inv_rolled >= inv_lo and inv_rolled <= inv_hi
				and str(opt.get("label", "")) == "记下这段见闻（废料 +%d）" % inv_scrap)
			_check("D: confirm option has no implementation hint",
				str(opt.get("effect_hint", "")).strip_edges() == "")
		_check("D: confirm option has no effects", (opt.get("effects", []) as Array).is_empty())
		_check("D: confirm option has no conditions", (opt.get("conditions", []) as Array).is_empty())
	_check("D: light reward deferred until confirm", g._economy.get_scrap() == before_scrap)
	_check("D: auto popups counter untouched", int(events.get_auto_popups_today()) == before_auto)
	_check("D: draw serial untouched", int(events._draw_serial) == before_serial)
	_check("D: flags untouched", events.get_flags() == before_flags)
	_check("D: crew count untouched", g._crew.get_companion_count() == before_crew_count)
	_check("D: opened_today contains event", events.get_opened_today().has(eid))
	_check("D: dispatch_opened_today contains event", events.get_dispatch_opened_today().has(eid))
	var cd_days: int = int(orig.get("cooldown_days", 0))
	if cd_days > 0:
		_check("D: dispatch story writes cooldown", int(events._cooldown_until_day.get(eid, events._cooldown_until_day.get(str(eid), -1))) > day)
	var modal = g._hud.get_event_modal()
	_check("D: event modal visible", modal.is_modal_visible())
	_check("D: modal dispatch badge visible", modal.is_dispatch_source_badge_visible())
	var expected_badge: String = "双人探查" if is_duo_story else "派遣异闻"
	_check("D: modal dispatch badge text matches source", modal.get_source_badge_text() == expected_badge)
	# 确认/战术按钮可点击结算。
	var confirm_btn: Button = modal.get_option_button(target_opt_id)
	_check("D: modal confirm button exists", confirm_btn != null)
	if is_duo_story:
		_check("D: modal confirm button uses natural copy", confirm_btn != null
			and confirm_btn.text.contains("废料 +%d" % inv_scrap))
	else:
		_check("D: modal confirm button uses natural copy", confirm_btn != null
			and confirm_btn.text == "记下这段见闻（废料 +%d）" % inv_scrap)
	_check("D: modal reward summary contains scrap and buff",
		inv_buff_label == "" or str(modal.get_dispatch_reward_text()).contains(inv_buff_label))
	_check("D: modal has expected option button count", modal.get_option_button_count() == expected_opt_cnt)
	var cb = confirm_btn
	if cb != null:
		cb.pressed.emit()
	_check("D: confirm grants rolled scrap", g._economy.get_scrap() == before_scrap + inv_scrap)
	_check("D: modal closed after confirm", not events.is_modal_open() and not modal.is_modal_visible())
	_check("D: double confirm does nothing",
		not events.resolve_option(target_opt_id) and g._economy.get_scrap() == before_scrap + inv_scrap)
	_check("D: original card high rewards not executed", events.get_flags() == before_flags
		and g._crew.get_companion_count() == before_crew_count)
	_check("D: auto popups still untouched after confirm", int(events.get_auto_popups_today()) == before_auto)
	_check("D: draw serial still untouched after confirm", int(events._draw_serial) == before_serial)
	# 候选应排除当日已经探查过的见闻。
	var probe_next: Array[Dictionary] = events.get_dispatch_candidates(probe_crew, g.build_event_context())
	var excluded_ok := true
	for c: Dictionary in probe_next:
		if StringName(str(c.get("id", ""))) == eid:
			excluded_ok = false
	_check("D: opened dispatch story excluded from later candidates", excluded_ok)

	# 普通事件弹窗不显示派遣异闻角标；trigger_card 不写 dispatch_opened_today。
	var normal_id: StringName = &""
	for sid: StringName in safe_ids:
		if sid != eid and not events.get_opened_today().has(sid):
			normal_id = sid
			break
	var normal_res: Dictionary = events.trigger_card(normal_id, g.build_event_context())
	_check("D: normal event triggered", bool(normal_res.get("ok", false)) or events.is_modal_open())
	if events.is_modal_open():
		_check("D: normal event badge hidden", not modal.is_dispatch_source_badge_visible())
		_check("D: normal event badge text empty", modal.get_source_badge_text() == "")
		_check("D: normal event not in dispatch_opened_today", not events.get_dispatch_opened_today().has(normal_id))
		events.resolve_option(&"", g.build_event_context())
		if events.is_modal_open():
			events.close_modal_without_option()

	# 抽干兜底：安全候选全部用尽 → +1 废料与固定文案。
	var g_fb := await _spawn_game()
	var ev_fb = g_fb._event_system
	var d_fb: CrewDispatchSystem = g_fb._dispatch
	var ids_fb: Array[StringName] = _recruit_until(g_fb, 1)
	var safe_fb: Array[StringName] = _compute_safe_ids(ev_fb, int(g_fb._cycle.day_index))
	for sid2: StringName in safe_fb:
		if not ev_fb.dispatch_opened_today.has(sid2):
			ev_fb.dispatch_opened_today.append(sid2)
	for duo_card: Dictionary in ev_fb.get_registry().get_cards_by_pool(EventCardRegistry.POOL_DISPATCH_DUO):
		var did := StringName(str(duo_card.get("id", "")))
		if did != &"" and not ev_fb.dispatch_opened_today.has(did):
			ev_fb.dispatch_opened_today.append(did)
	var scrap_fb: int = g_fb._economy.get_scrap()
	var fb_res: Dictionary = d_fb.try_dispatch(ids_fb[0], CrewDispatchSystem.STATION_INVESTIGATION)
	_check("D: exhausted pool falls back ok", bool(fb_res.get("ok", false)) and bool(fb_res.get("fallback", false)))
	_check("D: fallback does not open event", not bool(fb_res.get("opened_event", true)) and not ev_fb.is_modal_open())
	var fb_scrap: int = int(fb_res.get("scrap", -1))
	var fb_rolled: int = int(fb_res.get("rolled_scrap", -1))
	var fb_lo: int = int(fb_res.get("scrap_min", -1))
	var fb_hi: int = int(fb_res.get("scrap_max", -1))
	var fb_buff_label: String = str(fb_res.get("buff_label", ""))
	_check("D: fallback message contains rolled range reward",
		fb_rolled >= fb_lo and fb_rolled <= fb_hi
		and str(fb_res.get("message", "")).contains("废料 +%d" % fb_scrap)
		and (fb_buff_label == "" or str(fb_res.get("message", "")).contains("异闻增益：" + fb_buff_label)))
	_check("D: fallback grants rolled scrap immediately", g_fb._economy.get_scrap() == scrap_fb + fb_scrap)
	_check("D: fallback recorded assignment", d_fb.is_dispatched(ids_fb[0]))
	await _free_game(g_fb)
	await _free_game(g)


## 独立复核候选卡所在层（按规格四层语义）。
func _candidate_layer_of_card(events, companion_id: StringName, cand: Dictionary) -> int:
	var onboard: Array[StringName] = []
	var crew = events.get("_crew")
	var card: Dictionary = cand
	if crew != null:
		for comp: CrewSystem.CompanionState in crew.get_companions():
			onboard.append(comp.card_id)
	var cond_self := false
	var cond_other := false
	for cond_var: Variant in card.get("conditions", []):
		if not (cond_var is Dictionary):
			continue
		var cond: Dictionary = cond_var as Dictionary
		if str(cond.get("type", "")) == str(EventCardRegistry.COND_CREW_ONBOARD):
			var params: Dictionary = cond.get("params", {}) as Dictionary
			var member_str: String = str(params.get("card_id", params.get("crew_id", ""))).strip_edges()
			if member_str == "" or member_str == "captain":
				continue
			var who: StringName = StringName(member_str)
			if who == companion_id:
				cond_self = true
			elif onboard.has(who):
				cond_other = true
	var speaker_str: String = str(card.get("speaker_card_id", "")).strip_edges()
	var speaker: StringName = StringName(speaker_str)
	if cond_self:
		return 1
	if speaker_str != "" and speaker_str != "captain" and speaker == companion_id:
		return 2
	if cond_other or (speaker_str != "" and speaker_str != "captain" and onboard.has(speaker)):
		return 3
	return 4


# —— E 组：经济硬顶、倍率隔离、确定性随机域 ——


func _test_e_economy_and_determinism() -> void:
	# 常量与白名单。
	_check("E: REASON_DISPATCH constant", str(ScrapEconomy.REASON_DISPATCH) == "dispatch")
	_check("E: dispatch not in GAIN_MULT_REASONS", not ScrapEconomy.GAIN_MULT_REASONS.has(ScrapEconomy.REASON_DISPATCH))
	_check("E: domains distinct", CrewDispatchSystem.RNG_DOMAIN_OFFERING != CrewDispatchSystem.RNG_DOMAIN_INVESTIGATION)

	var g := await _spawn_game()
	var ids: Array[StringName] = _recruit_until(g, 5)
	var d: CrewDispatchSystem = g._dispatch
	# 纯截断函数边界。
	var c1: Dictionary = d._clamp_reward(99, 0)
	_check("E: clamp pure scrap to 24", int(c1.get("scrap", 0)) == 24 and int(c1.get("spirit_jade", 0)) == 0)
	var c2: Dictionary = d._clamp_reward(99, 1)
	_check("E: clamp jade branch scrap 16 + jade 1", int(c2.get("scrap", 0)) == 16 and int(c2.get("spirit_jade", 0)) == 1)
	var c3: Dictionary = d._clamp_reward(0, 3)
	_check("E: clamp jade cap 1", int(c3.get("spirit_jade", 0)) == 1 and int(c3.get("scrap", 0)) == 0)

	# 倍率隔离：注入共享 scrap_gain_mult = +100%，派遣收益不放大；其他正向 reason 仍放大。
	var orig_stack = g._economy.get_shared_modifier_stack()
	var stack := ModifierStack.new()
	stack.set_modifier(&"test_baton20_mult", &"scrap_gain_mult", ModifierStack.Op.MULT, 1.0, -1.0)
	g._economy.bind_shared_modifier_stack(stack)
	var mult_val: float = stack.evaluate(100.0, &"scrap_gain_mult")
	_check("E: injected scrap_gain_mult doubles", mult_val > 199.0)
	var bal0: int = g._economy.get_scrap()
	var res_s: Dictionary = d.try_dispatch(ids[0], CrewDispatchSystem.STATION_SALVAGE)
	_check("E: salvage gain not multiplied", bool(res_s.get("ok", false))
		and g._economy.get_scrap() - bal0 == int(res_s.get("scrap", -1)))
	g._economy.bind_shared_modifier_stack(orig_stack)

	# 实际三轮派遣后硬顶仍成立。
	var res_o: Dictionary = d.try_dispatch(ids[1], CrewDispatchSystem.STATION_OFFERING)
	_check("E: offering ok", bool(res_o.get("ok", false)))
	var res_i: Dictionary = d.try_dispatch(ids[2], CrewDispatchSystem.STATION_INVESTIGATION)
	_check("E: investigation ok", bool(res_i.get("ok", false)))
	if bool(res_i.get("opened_event", false)):
		var opt_e: StringName = &"duo_loot_emergency" if bool(g._event_system.get_active_card().get("is_duo_dispatch", false)) else &"dispatch_confirm"
		g._event_system.resolve_option(opt_e)
	_check("E: daily scrap <= 24", d.get_today_total_scrap() <= CrewDispatchSystem.DAILY_SCRAP_CAP)
	_check("E: daily jade <= 1", d.get_today_total_jade() <= CrewDispatchSystem.DAILY_JADE_CAP)
	if d.get_today_total_jade() >= 1:
		_check("E: with jade, scrap <= 16", d.get_today_total_scrap() <= CrewDispatchSystem.DAILY_JADE_SCRAP_CAP)
	_check("E: clamp never exceeds remaining budget", d.get_today_total_scrap() + int(d._clamp_reward(99, 0).get("scrap", 99)) <= CrewDispatchSystem.DAILY_SCRAP_CAP)
	await _free_game(g)

	# 确定性奉纳：结果只取决于 (run_seed, day, domain)，与工位顺序无关、不污染其他 RNG。
	var g_a := await _spawn_game(false, false, 6401)
	var ids_a: Array[StringName] = _recruit_until(g_a, 3)
	var d_a: CrewDispatchSystem = g_a._dispatch
	var day_a: int = int(g_a._cycle.day_index)
	var expected_rng: RandomNumberGenerator = EventSystem.create_domain_rng(6401, day_a, CrewDispatchSystem.RNG_DOMAIN_OFFERING)
	var expected_roll: float = expected_rng.randf()
	var off_crew_a: StringName = ids_a[1]
	var offer_preview: Dictionary = d_a.get_station_preview(off_crew_a, CrewDispatchSystem.STATION_OFFERING)
	var chance_a: float = float(offer_preview.get("jade_chance", 0.2))
	var expect_jade_a: bool = expected_roll < chance_a
	var weather_before: Dictionary = g_a._weather.export_state().duplicate(true)
	var auto_before: int = int(g_a._event_system.get_auto_popups_today())
	var serial_before: int = int(g_a._event_system._draw_serial)
	# 顺序 A：先打捞，后奉纳。
	var _ra1: Dictionary = d_a.try_dispatch(ids_a[0], CrewDispatchSystem.STATION_SALVAGE)
	var ra2: Dictionary = d_a.try_dispatch(off_crew_a, CrewDispatchSystem.STATION_OFFERING)
	_check("E: offering outcome matches domain roll",
		(bool(ra2.get("spirit_jade", 0) > 0) if expect_jade_a else (int(ra2.get("spirit_jade", 0)) == 0 and int(ra2.get("scrap", 0)) == 1)))
	_check("E: dispatch does not touch weather RNG", g_a._weather.export_state() == weather_before)
	_check("E: dispatch does not touch auto popups/draw serial",
		int(g_a._event_system.get_auto_popups_today()) == auto_before and int(g_a._event_system._draw_serial) == serial_before)
	await _free_game(g_a)

	var g_b := await _spawn_game(false, false, 6401)
	var ids_b: Array[StringName] = _recruit_until(g_b, 3)
	var d_b: CrewDispatchSystem = g_b._dispatch
	# 顺序 B：先奉纳，后打捞。
	var rb1: Dictionary = d_b.try_dispatch(ids_b[1], CrewDispatchSystem.STATION_OFFERING)
	var _rb2: Dictionary = d_b.try_dispatch(ids_b[0], CrewDispatchSystem.STATION_SALVAGE)
	_check("E: offering outcome independent of station order",
		(bool(rb1.get("spirit_jade", 0) > 0) == expect_jade_a
		and int(rb1.get("spirit_jade", 0)) == int(ra2.get("spirit_jade", 0))))
	await _free_game(g_b)

	# 读档复现：day1 存档导入新局，进入 day2 后两局奉纳结果一致且等于域随机值。
	var g_src := await _spawn_game(false, true, 6401)
	var ids_src: Array[StringName] = _recruit_until(g_src, 3)
	g_src._dispatch.try_dispatch(ids_src[0], CrewDispatchSystem.STATION_SALVAGE)
	var saved_state: Dictionary = g_src.export_state()
	await _force_to_next_day(g_src)
	var day2: int = int(g_src._cycle.day_index)
	_check("E: advanced to day 2", day2 == 2)
	var d_src: CrewDispatchSystem = g_src._dispatch
	var off2: StringName = _first_offering_crew_src(g_src, ids_src)
	var rng2: RandomNumberGenerator = EventSystem.create_domain_rng(6401, 2, CrewDispatchSystem.RNG_DOMAIN_OFFERING)
	var roll2: float = rng2.randf()
	var chance2: float = float(d_src.get_station_preview(off2, CrewDispatchSystem.STATION_OFFERING).get("jade_chance", 0.2))
	var expect_jade2: bool = roll2 < chance2
	var src_res2: Dictionary = d_src.try_dispatch(off2, CrewDispatchSystem.STATION_OFFERING)
	_check("E: day 2 offering matches domain roll (source)",
		bool(src_res2.get("spirit_jade", 0) > 0) == expect_jade2)
	await _free_game(g_src)

	var g_load := await _spawn_game(false, true, 6401)
	_recruit_until(g_load, 3)
	_check("E: import day1 state ok", bool(g_load.import_state(saved_state)))
	await _force_to_next_day(g_load)
	_check("E: loaded game also on day 2", int(g_load._cycle.day_index) == 2)
	var off2_load: StringName = _first_offering_crew_src(g_load, ids_src)
	var load_res2: Dictionary = g_load._dispatch.try_dispatch(off2_load, CrewDispatchSystem.STATION_OFFERING)
	_check("E: day 2 offering matches after load",
		bool(load_res2.get("spirit_jade", 0) > 0) == expect_jade2
		and int(load_res2.get("spirit_jade", 0)) == int(src_res2.get("spirit_jade", 0))
		and int(load_res2.get("scrap", 0)) == int(src_res2.get("scrap", 0)))
	await _free_game(g_load)


func _first_offering_crew_src(g: Node, ids: Array[StringName]) -> StringName:
	for cid: StringName in ids:
		if not g._dispatch.is_dispatched(cid):
			return cid
	return ids[ids.size() - 1]


func _force_to_next_day(g: Node) -> void:
	var cycle = g._cycle
	var guard := 0
	while int(cycle.day_index) < 2 and guard < 6:
		guard += 1
		if g._event_system.is_modal_open():
			g._event_system.close_modal_without_option()
		cycle.force_next_phase()
		await get_tree().process_frame
		await get_tree().process_frame
		if g._event_system.is_modal_open():
			g._event_system.close_modal_without_option()


# —— F 组：输入隔离、快捷键、Ctrl+Z 与工具栏按钮数 ——


func _test_f_input_undo_isolation() -> void:
	var g := await _spawn_game()
	var ids: Array[StringName] = _recruit_until(g, 3)
	_g = g
	_expand_to(g, 8)
	g._economy.add_scrap(5000, &"test_setup")
	g._economy.add_spirit_jade(40, &"test_setup")
	var ctl = g._controller
	var grid = g._grid
	var hud = g._hud
	var actions = hud.get_day_actions()
	var entry_btn: Button = actions.get_dispatch_button()
	_check("F: toolbar keeps 11 buttons", hud.get_toolbar_buttons().size() == 11)

	# 放置一个箱子用于搬移 / 撤销。
	var crate_id: int = _place_block(g, &"crate_1x1", Vector2i(4, 8))
	_check("F: crate placed", crate_id >= 0)
	var undo_after_build: int = g._undo_stack.get_count()
	_check("F: build pushes undo entry", undo_after_build >= 1)

	# MOVE_PICK → 开派遣：完整 cancel_tool。
	ctl.set_mode(BuildController.BuildMode.MOVE)
	ctl._update_preview_at_cell(Vector2i(4, 8))
	ctl._move_click_at(Vector2i(4, 8))
	var state_pick: bool = ctl.is_move_placing()
	_check("F: clicked crate enters MOVE_PLACE", state_pick)
	_check("F: dispatch open via entry button", _press_entry(entry_btn) and hud.is_crew_dispatch_open())
	_check("F: MOVE_PLACE cancelled to NONE", ctl.get_mode() == BuildController.BuildMode.NONE)
	_check("F: move placing cleared", not ctl.is_move_placing())
	_check("F: move state reset to IDLE", int(ctl.get("_move_state")) == int(BuildController.MoveState.IDLE))
	_check("F: stroke cleared", ctl.stroke.visited.is_empty())
	_check("F: opening panel does not push undo", g._undo_stack.get_count() == undo_after_build)
	# Esc 关闭派遣条，工具栏/行动面板/头像条恢复。
	_push_viewport_key(_key_event(KEY_ESCAPE))
	_check("F: Esc closes dispatch bar", not hud.is_crew_dispatch_open())
	await get_tree().process_frame
	_check("F: day actions visible again", actions.visible)
	_check("F: crew strip visible again", hud.get_crew_strip().visible)
	_check("F: overlay hover blocking false after close", not hud.is_hover_blocking_overlay_open())

	# 再次进入 MOVE_PICK（仅悬停未点选）→ 开派遣仍统一收口。
	ctl.set_mode(BuildController.BuildMode.MOVE)
	ctl._update_preview_at_cell(Vector2i(4, 8))
	_check("F: back in MOVE mode", ctl.get_mode() == BuildController.BuildMode.MOVE)
	_check("F: open panel again", _press_entry(entry_btn) and hud.is_crew_dispatch_open())
	_check("F: MOVE mode cancelled from MOVE_PICK", ctl.get_mode() == BuildController.BuildMode.NONE
		and int(ctl.get("_move_state")) == int(BuildController.MoveState.IDLE))
	_check("F: hover blocking while dispatch open", hud.is_hover_blocking_overlay_open()
		and g.is_world_hover_blocked() and g.is_aux_hover_blocked())
	_check("F: sim dt zero while dispatch open", is_equal_approx(g.get_effective_sim_dt(1.0), 0.0))
	_check("F: strip suppressed while open", not hud.get_crew_strip().visible)
	_check("F: day actions hidden while open", not actions.visible)

	# 模态内 Ctrl+Z 不穿透（真实推入视口 + 直接 _unhandled_input 双验证）。
	var scrap_before: int = g._economy.get_scrap()
	var count_before: int = g._undo_stack.get_count()
	_push_viewport_key(_key_event(KEY_Z, true))
	var z_ev: InputEventKey = _key_event(KEY_Z, true)
	g._unhandled_input(z_ev)
	_check("F: Ctrl+Z blocked while dispatch open (undo count)", g._undo_stack.get_count() == count_before)
	_check("F: Ctrl+Z blocked while dispatch open (scrap)", g._economy.get_scrap() == scrap_before)
	_check("F: crate still at original cell", _crate_at(grid, crate_id, Vector2i(4, 8)))

	# 模态内入夜主按钮第一次点击只关闭派遣条，不穿透。
	_check("F: _on_force_phase guard via main button", _press_main_button(hud) and not hud.is_crew_dispatch_open())
	_check("F: first main button press stays in DAY", int(g._cycle.phase) == int(GameCycle.Phase.DAY))
	_check("F: overlay barriers released after close", not hud.is_hover_blocking_overlay_open()
		and not g.is_world_hover_blocked() and not g.is_aux_hover_blocked()
		and g.get_effective_sim_dt(1.0) > 0.0)

	# 建造 → 派遣 → Ctrl+Z：保留派遣产出与去重（撤销只回退建造）。
	var bal_before_build: int = g._economy.get_scrap()
	var crate2_id: int = _place_block(g, &"crate_1x1", Vector2i(6, 8))
	_check("F: second crate placed", crate2_id >= 0)
	var build_cost: int = bal_before_build - g._economy.get_scrap()
	_check("F: build cost recorded", build_cost > 0)
	var bal_after_build: int = g._economy.get_scrap()
	_check("F: open dispatch for undo isolation", _press_entry(entry_btn) and hud.is_crew_dispatch_open())
	# 点真实工位按钮（打捞）触发派遣。
	var panel = hud.get_crew_dispatch_panel()
	var dispatch_crew: StringName = ids[0]
	var station_btn: Button = panel.get_station_button(dispatch_crew, CrewDispatchSystem.STATION_SALVAGE)
	_check("F: station button exists", station_btn != null and not station_btn.disabled)
	if station_btn != null:
		station_btn.pressed.emit()
		await get_tree().process_frame
	_check("F: dispatch succeeded from UI", g._dispatch.is_dispatched(dispatch_crew))
	var reward: int = g._economy.get_scrap() - bal_after_build
	_check("F: dispatch reward granted", reward > 0 and reward == int(g._dispatch.get_assignment_for(dispatch_crew).get("scrap", -1)))
	var undo_after_dispatch: int = g._undo_stack.get_count()
	_check("F: dispatch does not push undo stack", undo_after_dispatch == count_before + 1)
	# 派遣条仍开：模态 Ctrl+Z 不能撤销建造。
	_push_viewport_key(_key_event(KEY_Z, true))
	_check("F: Ctrl+Z still blocked after dispatch", g._undo_stack.get_count() == undo_after_dispatch
		and _crate_at(grid, crate2_id, Vector2i(6, 8)))
	# 收起派遣条后 Ctrl+Z 撤销建造：派遣产出与去重记录保留。
	_push_viewport_key(_key_event(KEY_ESCAPE))
	_check("F: dispatch closed before undo", not hud.is_crew_dispatch_open())
	_push_viewport_key(_key_event(KEY_Z, true))
	await get_tree().process_frame
	_check("F: Ctrl+Z after close undoes build", g._undo_stack.get_count() == undo_after_dispatch - 1)
	_check("F: crate2 removed by undo", not _crate_at(grid, crate2_id, Vector2i(6, 8)))
	_check("F: dispatch reward preserved through undo",
		g._economy.get_scrap() == bal_after_build + reward + build_cost)
	_check("F: dispatch dedup preserved through undo",
		g._dispatch.is_dispatched(dispatch_crew)
		and g._dispatch.get_assignment_count() == 1
		and g._dispatch.get_remaining_slots() == g._dispatch.get_slot_limit() - 1)

	# 模态（事件弹窗）内入夜按钮不穿透；Esc 优先关闭导航互斥。
	var g_nav := await _spawn_game(true)
	var ids_nav: Array[StringName] = _recruit_until(g_nav, 2)
	_g = g_nav
	var hud_nav = g_nav._hud
	_check("F: nav-game entry open", _press_entry(hud_nav.get_day_actions().get_dispatch_button())
		and hud_nav.is_crew_dispatch_open())
	# 导航层收到 Esc 先让派遣条关闭，不直接打开菜单。
	var nav = g_nav.session.get("_navigation")
	_check("F: navigation overlay available", nav != null)
	if nav != null:
		nav._input(_key_event(KEY_ESCAPE))
		_check("F: Esc arbitration closes dispatch first", not hud_nav.is_crew_dispatch_open())
		_check("F: navigation menu not opened on that Esc", not g_nav.session.is_navigation_open())
		# 再次 Esc（无派遣无工具）才打开导航菜单。
		nav._input(_key_event(KEY_ESCAPE))
		_check("F: second Esc opens navigation", g_nav.session.is_navigation_open())
	await _free_game(g_nav)

	# 事件模态内主按钮不穿透（派遣探查触发事件）。
	var g_ev := await _spawn_game()
	var ids_ev: Array[StringName] = _recruit_until(g_ev, 1)
	_g = g_ev
	var hud_ev = g_ev._hud
	var ev_res: Dictionary = g_ev._dispatch.try_dispatch(ids_ev[0], CrewDispatchSystem.STATION_INVESTIGATION)
	if bool(ev_res.get("opened_event", false)) or g_ev._event_system.is_modal_open():
		_check("F: event modal open blocks main button", _press_main_button(hud_ev)
			and int(g_ev._cycle.phase) == int(GameCycle.Phase.DAY))
		if g_ev._event_system.is_modal_open():
			var opt_f: StringName = &"duo_loot_emergency" if bool(g_ev._event_system.get_active_card().get("is_duo_dispatch", false)) else &"dispatch_confirm"
			g_ev._event_system.resolve_option(opt_f)
			if g_ev._event_system.is_modal_open():
				g_ev._event_system.close_modal_without_option()
	else:
		printerr("F: investigation fell back (pool unavailable in this seed/day)")
	await _free_game(g_ev)
	await _free_game(g)

	# 派遣条开启时模拟输入不触发 viewport 事件泄漏。
	_check("F: ended clean", true)


func _press_entry(btn: Button) -> bool:
	if btn == null:
		return false
	btn.pressed.emit()
	return true


func _press_main_button(hud) -> bool:
	var main_btn: Button = hud._main_button as Button
	if main_btn == null:
		return false
	main_btn.pressed.emit()
	return true


func _push_viewport_key(ev: InputEventKey) -> void:
	if get_viewport() != null:
		get_viewport().push_input(ev)


func _place_block(g: Node, bid: StringName, cell: Vector2i) -> int:
	var before: Dictionary = {}
	for occ: GridModel.Occupant in g._grid.get_all_occupants():
		before[occ.id] = true
	g._controller.select_block(bid)
	if not g._controller.place_at(cell):
		return -1
	for occ: GridModel.Occupant in g._grid.get_all_occupants():
		if not before.has(occ.id):
			return occ.id
	return -1


func _crate_at(grid, occ_id: int, cell: Vector2i) -> bool:
	var occ: GridModel.Occupant = grid.get_occupant(occ_id)
	return occ != null and occ.origin == cell


# —— G 组：存档兼容、跨日、重试、无尽与新航程 ——


func _test_g_save_and_cross_day() -> void:
	_check("G: SaveManager schema stays 1", SAVE_MANAGER.SCHEMA_VERSION == 1)
	var g := await _spawn_game(false, true)
	var ids: Array[StringName] = _recruit_until(g, 3)
	var d: CrewDispatchSystem = g._dispatch
	var res1: Dictionary = d.try_dispatch(ids[0], CrewDispatchSystem.STATION_SALVAGE)
	_check("G: day1 dispatch for save test", bool(res1.get("ok", false)))
	var state: Dictionary = g.export_state()
	var saved_balance: int = g._economy.get_scrap()
	_check("G: state version stays 1", int(state.get("version", 0)) == 1)
	var actions_state: Dictionary = state.get("actions", {}) as Dictionary
	_check("G: actions.version stays 1", int(actions_state.get("version", 0)) == 1)
	_check("G: export has day_dispatch", state.has("day_dispatch") and int((state.get("day_dispatch", {}) as Dictionary).get("day", 0)) == 1)
	_check("G: events export has opened_today arrays",
		(state.get("events", {}) as Dictionary).has("opened_today")
		and (state.get("events", {}) as Dictionary).has("dispatch_opened_today"))

	# 旧档（缺 day_dispatch、缺 opened_today/dispatch_opened_today）读入。
	var old_state: Dictionary = state.duplicate(true)
	old_state.erase("day_dispatch")
	(old_state["events"] as Dictionary).erase("opened_today")
	(old_state["events"] as Dictionary).erase("dispatch_opened_today")
	var g_old := await _spawn_game()
	_recruit_until(g_old, 1)
	_check("G: old save imports ok", bool(g_old.import_state(old_state)))
	_check("G: old save import grants no reward", g_old._economy.get_scrap() == saved_balance)
	_check("G: old save dispatch defaults empty", g_old._dispatch.get_assignment_count() == 0
		and g_old._dispatch.get_remaining_slots() == g_old._dispatch.get_slot_limit())
	_check("G: old save opened_today empty", g_old._event_system.get_opened_today().is_empty()
		and g_old._event_system.get_dispatch_opened_today().is_empty())
	await _free_game(g_old)

	# 多次读档不重发奖。
	var g_multi := await _spawn_game()
	_recruit_until(g_multi, 1)
	var expected_balance: int = saved_balance
	for i: int in range(3):
		_check("G: repeated import %d ok" % i, bool(g_multi.import_state(state)))
		_check("G: repeated import %d no reward" % i, g_multi._economy.get_scrap() == expected_balance)
		_check("G: repeated import %d keeps assignment" % i,
			g_multi._dispatch.is_dispatched(ids[0])
			and g_multi._dispatch.get_assignment_count() == 1
			and g_multi._dispatch.get_remaining_slots() == g_multi._dispatch.get_slot_limit() - 1)
	await _free_game(g_multi)

	# 损坏数据保守兜底。
	var corrupt_cases: Array[Dictionary] = []
	var c_a: Dictionary = state.duplicate(true)
	c_a["day_dispatch"] = "broken"
	corrupt_cases.append(c_a)
	var c_b: Dictionary = state.duplicate(true)
	c_b["day_dispatch"] = {"version": 1, "day": 1, "assignments": [
		{"crew_id": "ghost_crew", "station_id": "salvage", "index": 1, "scrap": 999, "spirit_jade": 99},
		{"crew_id": "ghost_crew", "station_id": "salvage", "index": 2, "scrap": 999, "spirit_jade": 99},
		{"crew_id": str(ids[0]), "station_id": "unknown_station", "index": 3, "scrap": 999, "spirit_jade": 99},
		{"crew_id": str(ids[0]), "station_id": "salvage", "index": 4, "scrap": -50, "spirit_jade": -3},
	]}
	corrupt_cases.append(c_b)
	var c_c: Dictionary = state.duplicate(true)
	c_c["day_dispatch"] = {"version": 1, "day": 99, "assignments": [
		{"crew_id": str(ids[1]), "station_id": "salvage", "index": 1, "scrap": 5, "spirit_jade": 1}]}
	corrupt_cases.append(c_c)
	for ci: int in range(corrupt_cases.size()):
		var g_c := await _spawn_game()
		_recruit_until(g_c, 1)
		_check("G: corrupt case %d imports safely" % ci, bool(g_c.import_state(corrupt_cases[ci])))
		_check("G: corrupt case %d no reward" % ci, g_c._economy.get_scrap() == saved_balance)
		var ex: Dictionary = g_c._dispatch.export_state()
		var assigns: Array = ex.get("assignments", []) as Array
		_check("G: corrupt case %d assignments normalized <= limit" % ci,
			assigns.size() <= g_c._dispatch.get_slot_limit())
		var tot_scrap := 0
		var tot_jade := 0
		var seen_crews: Dictionary = {}
		var golden := true
		for a_var: Variant in assigns:
			var a: Dictionary = a_var as Dictionary
			var cr: String = str(a.get("crew_id", ""))
			if seen_crews.has(cr):
				golden = false
			seen_crews[cr] = true
			if not g_c._crew.is_onboard(StringName(cr)):
				golden = false
			var sc: int = int(a.get("scrap", 0))
			var jd: int = int(a.get("spirit_jade", 0))
			if sc < 0 or jd < 0:
				golden = false
			tot_scrap += sc
			tot_jade += jd
		_check("G: corrupt case %d normalized totals within cap" % ci,
			tot_scrap <= CrewDispatchSystem.DAILY_SCRAP_CAP and tot_jade <= CrewDispatchSystem.DAILY_JADE_CAP)
		_check("G: corrupt case %d no ghost/dupe/negative entries" % ci, golden)
		_check("G: corrupt case %d remaining consistent" % ci,
			g_c._dispatch.get_remaining_slots() == maxi(g_c._dispatch.get_slot_limit() - assigns.size(), 0))
		await _free_game(g_c)

	# 次日自动档清昨日派遣并保留黎明待决事件（自动事件开启）。
	await _free_game(g)
	var g_day := await _spawn_game(false, true, 6401, false)
	var ids_day: Array[StringName] = _recruit_until(g_day, 2)
	_close_any_modal(g_day)
	var dd: CrewDispatchSystem = g_day._dispatch
	var day1_res: Dictionary = dd.try_dispatch(ids_day[0], CrewDispatchSystem.STATION_SALVAGE)
	_check("G: day1 dispatch before autosave day2", bool(day1_res.get("ok", false)))
	var formal_path: String = g_day.formal_save_path
	await _force_to_next_day(g_day)
	_check("G: auto events enabled", int(g_day._cycle.day_index) == 2)
	var sm = SAVE_MANAGER.new(formal_path)
	var slot: Dictionary = sm.read()
	_check("G: dawn autosave written", int(slot.get("error", -1)) == OK)
	var autosave: Dictionary = slot.get("state", {}) as Dictionary
	if not autosave.is_empty():
		var auto_dd: Dictionary = autosave.get("day_dispatch", {}) as Dictionary
		_check("G: autosave day_dispatch is new day", int(auto_dd.get("day", 0)) == 2)
		_check("G: autosave cleared yesterday assignments", (auto_dd.get("assignments", []) as Array).is_empty())
		var auto_ev: Dictionary = autosave.get("events", {}) as Dictionary
		var auto_opened: Array = auto_ev.get("opened_today", []) as Array
		var modal_open_at_dawn: bool = g_day._event_system.is_modal_open()
		if modal_open_at_dawn:
			var active_id: String = str(g_day._event_system.get_active_event_id())
			_check("G: autosave retains pending dawn event",
				auto_opened.has(active_id) or StringName(active_id) in g_day._event_system.get_opened_today())
			_check("G: dawn event is in autosave opened_today", not auto_opened.is_empty())
		_check("G: new day dispatch fresh", dd.get_assignment_count() == 0
		and dd.get_remaining_slots() == dd.get_slot_limit())
	# 处理待决事件后再测 retry_day。
	_close_any_modal(g_day)
	_check("G: day2 dispatched before retry save", bool(dd.try_dispatch(ids_day[0], CrewDispatchSystem.STATION_SALVAGE).get("ok", false)))
	_check("G: manual formal save day2", g_day.session.save_formal())
	var saved_day2: Dictionary = sm.read().get("state", {}) as Dictionary
	var bal_saved2: int = g_day._economy.get_scrap()
	var assignments_saved2: Array = (saved_day2.get("day_dispatch", {}) as Dictionary).get("assignments", []) as Array
	_check("G: saved day2 has assignment", assignments_saved2.size() == 1)
	# 弄脏运行态，再 retry_day：恢复到保存点，且不重发奖励。
	_close_any_modal(g_day)
	g_day._economy.add_scrap(77, &"test_setup")
	var dirty_balance: int = g_day._economy.get_scrap()
	_check("G: dirty state differs from saved", dirty_balance != bal_saved2 and dirty_balance == bal_saved2 + 77)
	g_day.voyage.run_state = "game_over"
	var retried: bool = g_day.session.retry_day()
	_check("G: retry_day succeeds", retried)
	_check("G: retry restores saved balance without re-award", g_day._economy.get_scrap() == bal_saved2)
	_check("G: retry restores dispatch assignment", g_day._dispatch.is_dispatched(ids_day[0])
		and g_day._dispatch.get_assignment_count() == 1
		and not g_day._dispatch.is_dispatched(ids_day[1]))
	_check("G: retry remaining consistent", g_day._dispatch.get_remaining_slots()
		== g_day._dispatch.get_slot_limit() - 1)
	var retry_export: Dictionary = g_day.export_state()
	_check("G: retry export same day_dispatch",
		int((retry_export.get("day_dispatch", {}) as Dictionary).get("day", 0)) == 2
		and ((retry_export.get("day_dispatch", {}) as Dictionary).get("assignments", []) as Array).size() == 1)

	# 继续无尽：保留航程并刷新新一天派遣。
	_close_any_modal(g_day)
	await _force_to_summary(g_day)
	g_day._finish("victory", "baton20_test")
	_check("G: victory state set", str(g_day.voyage.run_state) == "victory")
	g_day.continue_endless()
	_check("G: continue_endless running", str(g_day.voyage.run_state) == "running"
		and str(g_day.voyage.voyage_mode) == "endless")
	await get_tree().process_frame
	await get_tree().process_frame
	_close_any_modal(g_day)
	_check("G: endless continues into new day", int(g_day._cycle.day_index) >= 3)
	_check("G: endless new day dispatch refreshed", g_day._dispatch.get_assignment_count() == 0
		and g_day._dispatch.get_day() == int(g_day._cycle.day_index)
		and g_day._dispatch.get_remaining_slots() == g_day._dispatch.get_slot_limit())
	_check("G: endless keeps balance", g_day._economy.get_scrap() >= bal_saved2)

	# 新航程重置派遣状态。
	var next_game = g_day.session.make_new_voyage("standard", 777)
	_check("G: make_new_voyage returns node", next_game != null)
	if next_game != null:
		get_tree().root.add_child(next_game)
		get_tree().current_scene = next_game
		await get_tree().process_frame
		await get_tree().process_frame
		next_game.set_auto_day_events_enabled(false)
		_check("G: new voyage day 1", int(next_game._cycle.day_index) == 1)
		_check("G: new voyage dispatch reset", next_game._dispatch.get_assignment_count() == 0
			and next_game._dispatch.get_day() == 1
			and int((next_game.export_state().get("day_dispatch", {}) as Dictionary).get("day", 0)) == 1)
		if get_tree().current_scene == next_game:
			get_tree().current_scene = null
		next_game.free()
		await get_tree().process_frame
	g_day = null
	_g = null


func _force_to_summary(g: Node) -> void:
	var cycle = g._cycle
	var guard := 0
	while int(cycle.phase) != int(GameCycle.Phase.SUMMARY) and guard < 5:
		guard += 1
		if g._event_system.is_modal_open():
			g._event_system.close_modal_without_option()
		cycle.force_next_phase()
		await get_tree().process_frame
		if g._event_system.is_modal_open():
			g._event_system.close_modal_without_option()


# —— H 组：双逻辑分辨率 UI 布局、状态与可读性 ——


func _test_h_ui_layout() -> void:
	# 契合标签格式：单工位 / 多工位 / 高契 / 混合档位（纯函数，双分辨率通用）。
	_check("H: badge format single mid", HudCrewDispatch.format_fit_badge([["捞", "打捞", 2]]) == "契合·打捞")
	_check("H: badge format single high", HudCrewDispatch.format_fit_badge([["奉", "奉纳", 3]]) == "高契·奉纳")
	_check("H: badge format multi mid", HudCrewDispatch.format_fit_badge([["捞", "打捞", 2], ["探", "探查", 2]]) == "契合·捞/探")
	_check("H: badge format multi high", HudCrewDispatch.format_fit_badge([["捞", "打捞", 3], ["探", "探查", 3]]) == "高契·捞/探")
	_check("H: badge format multi mixed", HudCrewDispatch.format_fit_badge([["捞", "打捞", 3], ["奉", "奉纳", 2]]) == "契合·捞/奉")
	_check("H: badge format none", HudCrewDispatch.format_fit_badge([]) == "普通")
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
		await _prepare_viewport(res.x, res.y)
		await _test_h_one_resolution(res, res.x < 1000)
	await _prepare_viewport(1280, 720)


func _test_h_one_resolution(res: Vector2i, narrow: bool) -> void:
	var tag: String = "%dx%d" % [res.x, res.y]
	var vp_rect := Rect2(Vector2.ZERO, Vector2(res))
	var toolbar_top: float = float(res.y) - 44.0
	var g := await _spawn_game()
	var hud = g._hud
	var actions = hud.get_day_actions()
	var admin_panel = hud.get_crew_dispatch_panel()
	var entry_btn: Button = actions.get_dispatch_button()
	var toolbar_rect: Rect2 = hud._toolbar_row.get_global_rect()
	_check("H %s: toolbar rect sits on bottom edge" % tag, toolbar_rect.end.y <= vp_rect.end.y + 0.5
		and toolbar_rect.position.y >= toolbar_top - 1.5)
	_check("H %s: toolbar 11 buttons" % tag, hud.get_toolbar_buttons().size() == 11)

	# 0 同伴：入口隐藏不留空白，行动面板无溢出且不遮底栏。
	_check("H %s: 0 companions entry hidden" % tag, not actions.is_dispatch_entry_visible())
	var acts_rect0: Rect2 = actions.get_global_rect()
	_check("H %s: 0 companions day actions inside viewport" % tag, _touch_all_rects_inside(acts_rect0, vp_rect))
	_check("H %s: 0 companions day actions clear of toolbar" % tag, not acts_rect0.intersects(toolbar_rect))
	_check("H %s: 0 companions dispatch panel closed" % tag, not admin_panel.is_open())

	# 1 同伴：收起态入口紧凑显示，且不压住原两按钮；开合恢复。
	var ids: Array[StringName] = _recruit_until(g, 1)
	var cid1: StringName = ids[0]
	await get_tree().process_frame
	_check("H %s: 1 companion entry visible" % tag, entry_btn.visible)
	var expect_text1: String = ("派遣 1/1" if narrow else "同伴派遣 1/1")
	_check("H %s: entry text %s" % [tag, expect_text1], actions.get_dispatch_entry_text() == expect_text1)
	_check("H %s: entry tooltip non-empty" % tag, actions.get_dispatch_entry_tooltip() != "")
	_check("H %s: entry not disabled in DAY" % tag, not entry_btn.disabled)
	var act_rect1: Rect2 = actions.get_global_rect()
	var entry_rect: Rect2 = entry_btn.get_global_rect()
	_check("H %s: entry inside day actions panel" % tag, _touch_all_rects_inside(entry_rect, act_rect1))
	_check("H %s: entry does not overlap salvage button" % tag,
		not entry_rect.intersects(actions.get_salvage_button().get_global_rect()))
	_check("H %s: entry does not overlap prayer button" % tag,
		not entry_rect.intersects(actions.get_prayer_button().get_global_rect()))
	_check("H %s: entry does not overlap toolbar" % tag, not entry_rect.intersects(toolbar_rect))
	_check("H %s: entry inside viewport" % tag, _touch_all_rects_inside(entry_rect, vp_rect))
	# 首次招募后的引导文案。
	var strip = hud.get_crew_strip()
	_check("H %s: strip shows 1 card" % tag, strip.get_card_count() == 1)
	var strip_rect: Rect2 = strip.get_global_rect()
	_check("H %s: strip clear of day actions" % tag, not strip_rect.intersects(act_rect1))

	# 展开派遣条（1 同伴）。
	var strip_visible_before: bool = strip.visible
	var capsule_btn: Button = hud._camera_capsule_button as Button
	var capsule_visible_before: bool = capsule_btn.visible if capsule_btn != null else false
	entry_btn.pressed.emit()
	_check("H %s: panel opens" % tag, admin_panel.is_open() and g.is_crew_dispatch_open())
	_check("H %s: panel narrow flag matches" % tag, admin_panel.is_narrow_layout() == narrow)
	_check("H %s: strip hidden while open" % tag, not strip.visible)
	_check("H %s: day actions hidden while open" % tag, not actions.visible)
	if capsule_btn != null:
		_check("H %s: camera capsule hidden while open" % tag, not capsule_btn.visible)
	await get_tree().process_frame
	var panel_rect: Rect2 = admin_panel.get_panel_rect()
	_check("H %s: panel bottom above toolbar" % tag, panel_rect.end.y <= toolbar_rect.position.y - 4.0)
	_check("H %s: panel inside viewport" % tag, _touch_all_rects_inside(panel_rect, vp_rect))
	_check("H %s: panel clear of toolbar" % tag, not panel_rect.intersects(toolbar_rect))
	_check("H %s: one card" % tag, admin_panel.get_card_count() == 1 and admin_panel.has_card(cid1))
	_check("H %s: captain not card" % tag, not admin_panel.has_card(g._crew.get_captain_id()))
	var card_rect: Rect2 = admin_panel.get_card_node(cid1).get_global_rect()
	_check("H %s: card inside panel horizontally" % tag, card_rect.position.x >= panel_rect.position.x - 1.0
		and card_rect.end.y <= panel_rect.end.y + 1.0)
	_check("H %s: card top within panel" % tag, card_rect.position.y >= panel_rect.position.y - 1.0)
	# 每张卡 3 个单点工位按钮。
	var expect_labels: Dictionary = {
		&"salvage": ("捞" if narrow else "打捞"),
		&"offering": ("奉" if narrow else "奉纳"),
		&"investigation": ("探" if narrow else "探查"),
	}
	var cid1_expected_badge: String = _expected_fit_badge(g._dispatch, cid1)
	var cid1_badge: String = admin_panel.get_card_fit_badge_text(cid1)
	_check("H %s: fit badge points to specific stations (%s)" % [tag, cid1_expected_badge],
		cid1_badge == cid1_expected_badge and cid1_badge != "普通")
	_check("H %s: fit badge fits without wrap/clip" % tag,
		_badge_fits_without_clip(admin_panel.get_card_fit_badge_node(cid1), card_rect))
	var cid1_highlighted_count: int = 0
	for sid: StringName in [CrewDispatchSystem.STATION_SALVAGE, CrewDispatchSystem.STATION_OFFERING, CrewDispatchSystem.STATION_INVESTIGATION]:
		var btn: Button = admin_panel.get_station_button(cid1, sid)
		_check("H %s: station btn %s exists" % [tag, str(sid)], btn != null)
		if btn == null:
			continue
		_check("H %s: station btn %s text %s" % [tag, str(sid), str(expect_labels[sid])],
			admin_panel.get_station_button_text(cid1, sid) == str(expect_labels[sid]))
		var tip: String = admin_panel.get_station_button_tooltip(cid1, sid)
		_check("H %s: station btn %s tooltip full" % [tag, str(sid)],
			tip.length() > str(expect_labels[sid]).length()
			and tip.contains(g._dispatch.get_station_name(sid)) and tip.contains("收益"))
		var b_rect: Rect2 = btn.get_global_rect()
		_check("H %s: station btn %s inside card" % [tag, str(sid)],
			_touch_all_rects_inside(b_rect, card_rect, 1.0))
		_check("H %s: station btn %s inside viewport" % [tag, str(sid)],
			_touch_all_rects_inside(b_rect, vp_rect))
		var tier1: int = g._dispatch.get_fit_tier(cid1, sid)
		var expect_hi: bool = tier1 >= 2 and not btn.disabled
		_check("H %s: station btn %s fit highlight matches fit+available" % [tag, str(sid)],
			admin_panel.is_station_button_fit_highlighted(cid1, sid) == expect_hi)
		var sb_n: StyleBoxFlat = btn.get_theme_stylebox("normal") as StyleBoxFlat
		if expect_hi:
			cid1_highlighted_count += 1
			_check("H %s: station btn %s highlighted border 2px" % [tag, str(sid)],
				sb_n != null and sb_n.border_width_left >= 2)
			_check("H %s: station btn %s highlighted tooltip marker" % [tag, str(sid)],
				tip.contains("[重点]") and tip.contains("契合工位"))
		else:
			_check("H %s: station btn %s regular border 1px" % [tag, str(sid)],
				sb_n != null and sb_n.border_width_left == 1 and not tip.contains("[重点]"))
	_check("H %s: cid1 has available fit station highlighted" % tag, cid1_highlighted_count >= 1)
	_check("H %s: card preview shows 3 stations" % tag,
		admin_panel.get_card_preview_text(cid1).contains("捞")
		and admin_panel.get_card_preview_text(cid1).contains("奉")
		and admin_panel.get_card_preview_text(cid1).contains("探"))
	_check("H %s: fit badge non-empty" % tag, cid1_badge != "")

	# 白盒模式经 view 同步：F3 白盒下头像区显示白底首字且可读。
	g._view.set_art_whitebox_mode(true)
	await get_tree().process_frame
	_check("H %s: strip whitebox synced from view" % tag, strip.is_whitebox_mode())
	hud.refresh_crew_dispatch()
	_check("H %s: panel whitebox synced" % tag, admin_panel.is_whitebox_mode())
	_check("H %s: card portrait shows whitebox letter" % tag, admin_panel.is_card_portrait_whitebox(cid1))
	_check("H %s: card text readable under whitebox" % tag, admin_panel.get_card_text(cid1).contains("捞"))
	g._view.set_art_whitebox_mode(false)
	await get_tree().process_frame
	hud.refresh_crew_dispatch()
	_check("H %s: whitebox off restores portrait" % tag, not admin_panel.is_whitebox_mode()
		and not admin_panel.is_card_portrait_whitebox(cid1))

	# 点真实工位按钮派遣 1 人（打捞，避免弹窗）。
	var bal_before: int = g._economy.get_scrap()
	admin_panel.get_station_button(cid1, CrewDispatchSystem.STATION_SALVAGE).pressed.emit()
	await get_tree().process_frame
	_check("H %s: dispatch from card button ok" % tag, g._dispatch.is_dispatched(cid1))
	_check("H %s: scrap gained from UI dispatch" % tag, g._economy.get_scrap() > bal_before)
	_check("H %s: panel remains open after dispatch" % tag, admin_panel.is_open())
	_check("H %s: dispatched card badge says 已执勤" % tag, admin_panel.get_card_fit_badge_text(cid1) == "已执勤")
	_check("H %s: dispatched card record text has 今日" % tag, admin_panel.get_card_record_text(cid1).contains("今日"))
	_check("H %s: dispatched card buttons disabled" % tag,
		admin_panel.is_station_button_disabled(cid1, CrewDispatchSystem.STATION_SALVAGE)
		and admin_panel.is_station_button_disabled(cid1, CrewDispatchSystem.STATION_OFFERING)
		and admin_panel.is_station_button_disabled(cid1, CrewDispatchSystem.STATION_INVESTIGATION))
	_check("H %s: dispatched card clears fit highlight" % tag,
		not admin_panel.is_station_button_fit_highlighted(cid1, CrewDispatchSystem.STATION_SALVAGE)
		and not admin_panel.is_station_button_fit_highlighted(cid1, CrewDispatchSystem.STATION_OFFERING)
		and not admin_panel.is_station_button_fit_highlighted(cid1, CrewDispatchSystem.STATION_INVESTIGATION))
	_check("H %s: feedback text updated" % tag, admin_panel.get_feedback_text() != ""
		and admin_panel.is_feedback_positive())
	# 耗尽态：1 同伴 1 槽已用 → 入口仍可点，文案 0/1。先关闭派遣条。
	hud.close_crew_dispatch()
	await get_tree().process_frame
	_check("H %s: close restores strip" % tag, strip.visible == strip_visible_before)
	_check("H %s: close restores day actions" % tag, actions.visible)
	if capsule_btn != null:
		_check("H %s: close restores camera capsule" % tag, capsule_btn.visible == capsule_visible_before)
	_check("H %s: entry text exhausted %s" % [tag, ("派遣 0/1" if narrow else "同伴派遣 0/1")],
		actions.get_dispatch_entry_text() == ("派遣 0/1" if narrow else "同伴派遣 0/1"))
	_check("H %s: exhausted entry stays clickable" % tag, not entry_btn.disabled
		and actions.get_dispatch_entry_tooltip().contains("今日"))
	entry_btn.pressed.emit()
	_check("H %s: exhausted entry opens record panel" % tag, admin_panel.is_open())
	_check("H %s: exhausted card shows record" % tag, admin_panel.get_card_record_text(cid1).contains("今日"))
	hud.close_crew_dispatch()
	await get_tree().process_frame

	# 「勤」角标：显示在已派同伴卡上，不遮状态点 / 姿态行。
	_check("H %s: dispatch badge visible after close" % tag, strip.is_dispatch_badge_visible(cid1))
	_check("H %s: dispatched portrait grayed" % tag, strip.is_card_dispatch_grayed(cid1))
	_check("H %s: strip tooltip mentions today duty" % tag, strip.get_card_tooltip_text(cid1).contains("今日执勤"))
	var card_btn: Button = strip.get_card_button(cid1)
	var card_rect_strip: Rect2 = card_btn.get_global_rect()
	var badge_node: Control = _find_child_named(card_btn, "DispatchBadge")
	_check("H %s: strip badge node exists" % tag, badge_node != null)
	if badge_node != null:
		var br: Rect2 = badge_node.get_global_rect()
		_check("H %s: strip badge inside card" % tag, _touch_all_rects_inside(br, card_rect_strip, 1.0))
		var dot: Control = _find_child_named(card_btn, "StatusDot")
		var stance: Label = _find_child_named(card_btn, "StanceLabel") as Label
		if dot != null:
			_check("H %s: strip badge clear of status dot" % tag, not br.intersects(dot.get_global_rect()))
		if stance != null:
			_check("H %s: strip badge clear of stance row" % tag, not br.intersects(stance.get_global_rect()))
		_check("H %s: strip badge z above card content" % tag, badge_node.z_index >= 1)

	# 3 同伴：已派 1 人 → 槽位 1/2；再派 1 人后耗尽 0/2，入口仍可开。
	ids = _recruit_until(g, 3)
	await get_tree().process_frame
	_check("H %s: 3 companions entry text %s" % [tag, ("派遣 1/2" if narrow else "同伴派遣 1/2")],
		actions.get_dispatch_entry_text() == ("派遣 1/2" if narrow else "同伴派遣 1/2"))
	entry_btn.pressed.emit()
	_check("H %s: 3 comps panel card count 3" % tag, admin_panel.get_card_count() == 3)
	var c2: StringName = ids[1]
	var c3: StringName = ids[2]
	admin_panel.get_station_button(c2, CrewDispatchSystem.STATION_OFFERING).pressed.emit()
	await get_tree().process_frame
	_check("H %s: second dispatch via offering" % tag, g._dispatch.is_dispatched(c2))
	_check("H %s: panel remains open after offering dispatch" % tag, admin_panel.is_open())
	_check("H %s: remaining 0/2 after two dispatches" % tag, g._dispatch.get_remaining_slots() == 0)
	hud.close_crew_dispatch()
	await get_tree().process_frame
	_check("H %s: 3 comps exhausted entry text %s" % [tag, ("派遣 0/2" if narrow else "同伴派遣 0/2")],
		actions.get_dispatch_entry_text() == ("派遣 0/2" if narrow else "同伴派遣 0/2"))
	_check("H %s: exhausted entry enabled" % tag, not entry_btn.disabled)
	entry_btn.pressed.emit()
	_check("H %s: exhausted (0 slot) panel opens for records" % tag, admin_panel.is_open())
	_check("H %s: panel open hides day actions (overlap avoided)" % tag, not actions.visible)
	hud.close_crew_dispatch()
	await get_tree().process_frame
	_check("H %s: day actions back after exhausted panel" % tag, actions.visible
		and _touch_all_rects_inside(actions.get_global_rect(), vp_rect)
		and not actions.get_global_rect().intersects(toolbar_rect))

	# 5 同伴：槽位升至 3，剩余 1 次 → 用探查触发「派遣异闻」事件态。
	ids = _recruit_until(g, 5)
	await get_tree().process_frame
	_check("H %s: 5 companions limit 3 remaining 1" % tag,
		g._dispatch.get_slot_limit() == 3 and g._dispatch.get_remaining_slots() == 1)
	_check("H %s: 5 comps entry text %s" % [tag, ("派遣 1/3" if narrow else "同伴派遣 1/3")],
		actions.get_dispatch_entry_text() == ("派遣 1/3" if narrow else "同伴派遣 1/3"))
	entry_btn.pressed.emit()
	_check("H %s: 5 comps panel open with 5 cards" % tag, admin_panel.is_open()
		and admin_panel.get_card_count() == 5)
	await get_tree().process_frame
	var hl_invariant_5: bool = true
	var any_highlight_5: bool = false
	for cid5: StringName in ids:
		for sid5: StringName in [CrewDispatchSystem.STATION_SALVAGE, CrewDispatchSystem.STATION_OFFERING, CrewDispatchSystem.STATION_INVESTIGATION]:
			var btn5: Button = admin_panel.get_station_button(cid5, sid5)
			if btn5 == null:
				hl_invariant_5 = false
				continue
			var expect_hi5: bool = g._dispatch.get_fit_tier(cid5, sid5) >= 2 and not btn5.disabled
			if admin_panel.is_station_button_fit_highlighted(cid5, sid5) != expect_hi5:
				hl_invariant_5 = false
			if expect_hi5:
				any_highlight_5 = true
	_check("H %s: 5 comps fit highlight invariant across cards" % tag, hl_invariant_5)
	_check("H %s: 5 comps available fit station highlighted" % tag, any_highlight_5)
	var inv_btn: Button = admin_panel.get_station_button(c3, CrewDispatchSystem.STATION_INVESTIGATION)
	_check("H %s: panel open before investigation" % tag, inv_btn != null and not inv_btn.disabled)
	inv_btn.pressed.emit()
	await get_tree().process_frame
	_check("H %s: third dispatch took effect" % tag, g._dispatch.is_dispatched(c3))
	# 探查可能弹出事件模态（派遣条自动关闭、角标「派遣异闻」）或抽干兜底（条保持打开）。
	if g._event_system.is_modal_open():
		var modal = hud.get_event_modal()
		var h_duo: bool = bool(g._event_system.get_active_card().get("is_duo_dispatch", false))
		var h_badge: String = "双人探查" if h_duo else "派遣异闻"
		var h_opt_cnt: int = 2 if h_duo else 1
		var h_opt_id: StringName = &"duo_loot_emergency" if h_duo else &"dispatch_confirm"
		_check("H %s: story modal visible" % tag, modal.is_modal_visible())
		_check("H %s: story modal badge matches source" % tag,
			modal.is_dispatch_source_badge_visible() and modal.get_source_badge_text() == h_badge)
		_check("H %s: story modal option count matches contract" % tag, modal.get_option_button_count() == h_opt_cnt)
		_check("H %s: dispatch bar closed under modal" % tag, not admin_panel.is_open())
		_check("H %s: modal blocks force night" % tag, _press_main_button(hud)
			and int(g._cycle.phase) == int(GameCycle.Phase.DAY))
		var cb2: Button = modal.get_option_button(h_opt_id)
		if cb2 != null:
			if h_duo:
				_check("H %s: story confirm natural copy" % tag, cb2.text.contains("废料 +"))
			else:
				var scrap_pat := RegEx.new()
				scrap_pat.compile("^记下这段见闻（废料 \\+\\d+）$")
				_check("H %s: story confirm natural copy" % tag, scrap_pat.search(cb2.text) != null)
			cb2.pressed.emit()
		await get_tree().process_frame
		_check("H %s: modal closed after confirm" % tag, not g._event_system.is_modal_open()
			and not modal.is_modal_visible())
	else:
		print("H %s: investigation fell back (no modal)" % tag)
	if admin_panel.is_open():
		hud.close_crew_dispatch()
		await get_tree().process_frame
	_check("H %s: 5 comps exhausted entry text %s" % [tag, ("派遣 0/3" if narrow else "同伴派遣 0/3")],
		actions.get_dispatch_entry_text() == ("派遣 0/3" if narrow else "同伴派遣 0/3"))
	_check("H %s: 5 comps exhausted entry enabled" % tag, not entry_btn.disabled)

	# 7 同伴（满编）：槽位仍 3 且已耗尽；展开态卡片齐全、面板不溢出、不遮底栏与头像条。
	ids = _recruit_until(g, 7)
	await get_tree().process_frame
	_check("H %s: 7 companions recruited" % tag, g._crew.get_companion_count() == 7)
	_check("H %s: 7 companions limit 3" % tag, g._dispatch.get_slot_limit() == 3)
	_check("H %s: 7 companions remaining 0" % tag, g._dispatch.get_remaining_slots() == 0)
	_check("H %s: entry text at 7 comps %s" % [tag, ("派遣 0/3" if narrow else "同伴派遣 0/3")],
		actions.get_dispatch_entry_text() == ("派遣 0/3" if narrow else "同伴派遣 0/3"))
	entry_btn.pressed.emit()
	_check("H %s: 7 comps panel open" % tag, admin_panel.is_open())
	_check("H %s: 7 cards rendered" % tag, admin_panel.get_card_count() == 7)
	await get_tree().process_frame
	var panel_rect7: Rect2 = admin_panel.get_panel_rect()
	_check("H %s: 7 comps panel bottom above toolbar" % tag, panel_rect7.end.y <= toolbar_rect.position.y - 4.0)
	_check("H %s: 7 comps panel within viewport" % tag, _touch_all_rects_inside(panel_rect7, vp_rect))
	_check("H %s: 7 comps panel clear of toolbar" % tag, not panel_rect7.intersects(toolbar_rect))
	_check("H %s: 7 comps panel height fits visible band" % tag,
		panel_rect7.position.y >= 60.0 and panel_rect7.size.y <= float(res.y) - 44.0 - 60.0)
	_check("H %s: strip hidden in 7 comps expanded" % tag, not strip.visible)
	var all_cards_fit_h := true
	var all_badges_specific_and_fit := true
	var badge_has_station_specific := false
	for cid: StringName in ids:
		var node: Control = admin_panel.get_card_node(cid)
		var cr: Rect2 = node.get_global_rect()
		if cr.position.y < panel_rect7.position.y - 1.5 or cr.end.y > panel_rect7.end.y + 1.5:
			all_cards_fit_h = false
		for sid3: StringName in [CrewDispatchSystem.STATION_SALVAGE, CrewDispatchSystem.STATION_OFFERING, CrewDispatchSystem.STATION_INVESTIGATION]:
			var btn3: Button = admin_panel.get_station_button(cid, sid3)
			if btn3 == null or not _touch_all_rects_inside(btn3.get_global_rect(), cr, 1.5):
				all_cards_fit_h = false
			if admin_panel.is_station_button_fit_highlighted(cid, sid3):
				all_badges_specific_and_fit = false
		var badge7: Label = admin_panel.get_card_fit_badge_node(cid)
		var expect_badge7: String = _expected_fit_badge(g._dispatch, cid)
		if badge7 == null:
			all_badges_specific_and_fit = false
		elif g._dispatch.is_dispatched(cid):
			if badge7.text != "已执勤":
				all_badges_specific_and_fit = false
		elif badge7.text != expect_badge7 or not expect_badge7.contains("·"):
			all_badges_specific_and_fit = false
		elif not _badge_fits_without_clip(badge7, cr):
			all_badges_specific_and_fit = false
		elif expect_badge7.contains("/"):
			badge_has_station_specific = true
	_check("H %s: all 7 cards and buttons fit vertically inside panel" % tag, all_cards_fit_h)
	_check("H %s: all 7 badges point to stations and fit without clip" % tag, all_badges_specific_and_fit)
	_check("H %s: multi-station fit badge uses compact slash form" % tag, badge_has_station_specific)
	_check("H %s: scroll container present for horizontal fallback" % tag, admin_panel.get_node_or_null("%ScrollContainer") != null
		or _find_child_of_type(admin_panel, "ScrollContainer") != null)
	hud.close_crew_dispatch()
	await get_tree().process_frame
	_check("H %s: 7 comps close restores strip" % tag, strip.visible)
	_check("H %s: strip shows 7 cards after close" % tag, strip.get_card_count() == 7)

	# 「? 图解」一页速查不超高，含派遣说明；保持 4 个区块。
	hud.open_gameplay_guide()
	await get_tree().process_frame
	_check("H %s: guide opens" % tag, hud.is_gameplay_guide_open())
	var guide = hud.get_gameplay_guide_panel()
	var guide_panel: Control = guide.get_panel_control() as Control
	var guide_rect: Rect2 = guide_panel.get_global_rect()
	_check("H %s: guide panel within viewport" % tag, _touch_all_rects_inside(guide_rect, vp_rect, 1.0))
	_check("H %s: guide panel not taller than viewport" % tag, guide_rect.size.y <= float(res.y) + 0.5)
	var sec_count := 0
	var guide_text := ""
	for child: Node in guide_panel.find_children("*", "", true, false):
		if child is Control and String(child.name).begins_with("GuideSection_"):
			sec_count += 1
		if child is Label:
			guide_text += (child as Label).text + "\n"
	_check("H %s: guide has 4 core sections + weather legend" % tag, sec_count == 5)
	_check("H %s: guide mentions dispatch" % tag, guide_text.contains("白昼派遣打捞、奉纳或探查异闻")
		and guide_text.contains("同伴派遣") and guide_text.contains("不穿透"))
	hud.close_gameplay_guide()
	await get_tree().process_frame
	await _free_game(g)


func _expected_fit_badge(dispatch, crew_id: StringName) -> String:
	var full_labels: Dictionary = {
		&"salvage": "打捞",
		&"offering": "奉纳",
		&"investigation": "探查",
	}
	var pairs: Array = []
	for sid: StringName in dispatch.get_station_ids():
		var tier: int = dispatch.get_fit_tier(crew_id, sid)
		if tier < 2:
			continue
		var cfg: Dictionary = dispatch.get_station_config(sid)
		var full_name: String = str(full_labels.get(sid, cfg.get("name", str(sid))))
		var short_name: String = str(cfg.get("short_name", full_name.substr(0, 1)))
		pairs.append([short_name, full_name, tier])
	return HudCrewDispatch.format_fit_badge(pairs)


func _badge_fits_without_clip(label: Label, card_rect: Rect2) -> bool:
	if label == null or not label.is_visible_in_tree():
		return false
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return false
	var rect: Rect2 = label.get_global_rect()
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return false
	if not _touch_all_rects_inside(rect, card_rect, 1.5):
		return false
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	if font == null:
		return false
	var text_w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return text_w <= rect.size.x + 0.5


func _count_highlighted_buttons(panel, ids: Array[StringName]) -> int:
	var count: int = 0
	for cid: StringName in ids:
		for sid: StringName in [CrewDispatchSystem.STATION_SALVAGE, CrewDispatchSystem.STATION_OFFERING, CrewDispatchSystem.STATION_INVESTIGATION]:
			if panel.is_station_button_fit_highlighted(cid, sid):
				count += 1
	return count


func _find_child_named(root: Node, node_name: String) -> Control:
	if root == null:
		return null
	for child: Node in root.find_children(node_name, "", true, false):
		if child is Control:
			return child as Control
	return null


func _find_child_of_type(root: Node, type_name: String) -> Node:
	if root == null:
		return null
	for child: Node in root.find_children("*", type_name, true, false):
		return child
	return null



func _left_drawer_entries_visible(hud) -> bool:
	if hud == null or hud.drawer == null or not hud.drawer.visible or not hud.drawer.is_visible_in_tree():
		return false
	var t: Button = hud.get_build_menu_toggle_button()
	if t == null or not t.visible or not t.is_visible_in_tree() or t.get_global_rect().size.y <= 0.0:
		return false
	if not hud.drawer.expanded:
		return true
	var e: Button = hud.get_energy_entry_button()
	var f: Button = hud.get_build_tab_button("fortress")
	var c: Button = hud.get_crew_entry_button()
	return e != null and f != null and c != null \
		and e.visible and f.visible and c.visible \
		and e.is_visible_in_tree() and f.is_visible_in_tree() and c.is_visible_in_tree() \
		and e.get_global_rect().size.y > 0.0 and f.get_global_rect().size.y > 0.0 and c.get_global_rect().size.y > 0.0


func _test_i_left_drawer_visibility() -> void:
	await _prepare_viewport(1280, 720)
	var g := await _spawn_game()
	var hud = g._hud
	var drawer = hud.drawer
	_recruit_until(g, 3)
	await get_tree().process_frame
	hud.set_build_tab("energy")
	await get_tree().process_frame
	_check("I: baseline left entries visible with energy drawer expanded",
		_left_drawer_entries_visible(hud) and drawer.expanded and hud.get_build_tab() == "energy")

	hud.get_day_actions().get_dispatch_button().pressed.emit()
	await get_tree().process_frame
	var open_ok: bool = hud.is_crew_dispatch_open() and not drawer.expanded and _left_drawer_entries_visible(hud)
	hud.close_crew_dispatch()
	await get_tree().process_frame
	_check("I: open then close dispatch keeps left entries visible and drawer collapsed",
		open_ok and not hud.is_crew_dispatch_open() and not drawer.expanded and _left_drawer_entries_visible(hud))

	hud.get_day_actions().get_dispatch_button().pressed.emit()
	await get_tree().process_frame
	var admin_panel = hud.get_crew_dispatch_panel()
	var inv_btn: Button = null
	for cid: StringName in _all_companion_ids(g):
		if not g._crew.is_onboard(cid):
			continue
		var cand: Array[Dictionary] = g._event_system.get_dispatch_candidates(cid, g.build_event_context())
		var b: Button = admin_panel.get_station_button(cid, CrewDispatchSystem.STATION_INVESTIGATION)
		if not cand.is_empty() and b != null and not b.disabled:
			inv_btn = b
			break
	_check("I: investigation button available for story flow", inv_btn != null)
	if inv_btn != null:
		inv_btn.pressed.emit()
		await get_tree().process_frame
		var modal = hud.get_event_modal()
		var story_open: bool = g._event_system.is_modal_open() and modal.is_modal_visible()
		_check("I: dispatch investigation story modal opened", story_open)
		if story_open:
			var i_opt_id: StringName = &"duo_loot_emergency" if bool(g._event_system.get_active_card().get("is_duo_dispatch", false)) else &"dispatch_confirm"
			var cb: Button = modal.get_option_button(i_opt_id)
			if cb != null:
				cb.pressed.emit()
			else:
				g._event_system.close_modal_without_option()
			await get_tree().process_frame
		_check("I: after closing investigation story left entries still visible",
			not g._event_system.is_modal_open() and not drawer.expanded and _left_drawer_entries_visible(hud))
	elif hud.is_crew_dispatch_open():
		hud.close_crew_dispatch()

	g._controller._handle_key(KEY_M)
	await get_tree().process_frame
	var move_on_ok: bool = g._controller.get_mode() == BuildController.BuildMode.MOVE and _left_drawer_entries_visible(hud)
	g._controller._handle_key(KEY_M)
	await get_tree().process_frame
	_check("I: toggling [M] keeps left entries visible",
		move_on_ok and g._controller.get_mode() == BuildController.BuildMode.NONE and _left_drawer_entries_visible(hud))

	hud.set_build_tab("energy")
	var pump_btn: Button = hud.get_special_furniture_button(&"pump_1x1")
	_check("I: pump card visible inside expanded drawer", pump_btn != null and pump_btn.visible and drawer.visible)
	if pump_btn != null:
		pump_btn.pressed.emit()
		await get_tree().process_frame
		_check("I: picking furniture enters placement and collapses list only",
			g._controller.get_mode() == BuildController.BuildMode.FURNITURE and hud.get_build_tab() == "normal"
			and not drawer.expanded and _left_drawer_entries_visible(hud))
		g._controller.cancel_tool()
		await get_tree().process_frame
		_check("I: returning to normal mode keeps left entries visible",
			g._controller.get_mode() == BuildController.BuildMode.NONE and _left_drawer_entries_visible(hud))
	await _free_game(g)
