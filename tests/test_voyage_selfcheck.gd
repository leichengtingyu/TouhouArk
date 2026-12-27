extends Node

var passed := 0
var failed := 0


func check(label: String, ok: bool) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _ready() -> void:
	var gallery_path: String = OS.get_temp_dir().path_join("touhouark_voyage_gallery_%d.json" % OS.get_process_id())
	var g: Node = load("res://scenes/m2_sandbox.tscn").instantiate()
	g.launch_seed = WeatherSystem.DEFAULT_RUN_SEED
	# 第 8 棒：测试图鉴路径必须隔离，严禁污染玩家 user://art_gallery.json。
	g.artwork_gallery_path = gallery_path
	add_child(g)
	var c: GameCycle = g._cycle
	var h: HazardManager = g._hazards
	var v = g.voyage
	var f: FloodSystem = g._flood
	var econ: ScrapEconomy = g._economy
	var initial: Dictionary = g.export_state()
	for prayer: bool in [true, false]:
		for perfect: bool in [false, true]:
			probe_economy(g, prayer, perfect)
			check("reset probe", g.import_state(initial))
	g.set_auto_day_events_enabled(false)
	check("empty", v.weighted([]) == 0)
	check("prayer", g.perform_day_prayer() and econ.get_spirit_jade() == 1)
	c.force_next_phase()
	h.apply_flood_damage(h.get_hull())
	check("lethal", v.run_state == "game_over" and v.end_reason == "hull_destroyed" and g.voyage_ui.curtain.visible)
	var frozen: Dictionary = g.export_state()
	c.advance(100)
	h.advance(100)
	g._process(100)
	check("freeze", g.export_state() == frozen and not g.can_process())
	check("no terminal event", g.trigger_salvage_event().is_empty() and not g.is_event_modal_open())
	check("restore day", g.import_state(initial))
	var main := FloodSystem.Compartment.new()
	for x in range(10):
		main.cells.append(Vector2i(x, 7))
		main.cells.append(Vector2i(x, 8))
		main.column_spans[x] = Vector2i(7, 8)
	main.min_row = 7
	main.max_row = 8
	main.total_columns = 10
	main.level = 95
	var corner := FloodSystem.Compartment.new()
	corner.id = 1
	corner.cells = [Vector2i(12, 7), Vector2i(12, 8)]
	corner.column_spans[12] = Vector2i(7, 8)
	corner.min_row = 7
	corner.max_row = 8
	corner.total_columns = 1
	var rooms := f._compartments
	f._compartments = [main, corner] as Array[FloodSystem.Compartment]
	check("weighted dry corner", is_equal_approx(g.water_ratio(), 19.0 / 22.0))
	g._process(3)
	check("warning", v.capsize_timer == 3 and g.voyage_ui.warning.visible)
	main.level = 60
	g._process(1)
	check("decay", v.capsize_timer == 2.0 and not g.voyage_ui.warning.visible)
	g._process(2)
	check("floor", v.capsize_timer == 0)
	main.level = 95
	g._process(9.5)
	check("not early", v.run_state == "running")
	g._process(0.5)
	check("capsized", v.end_reason == "capsized" and v.run_state == "game_over")
	f._compartments = rooms
	check("reset", g.import_state(initial))
	h.apply_flood_damage(h.get_hull() - 1)
	var events: EventSystem = g._event_system
	events.trigger_card(&"salvage_ghost_lantern_buoy", g.build_event_context())
	check("fatal choice", events.resolve_option(&"haul_copper_box") and v.end_reason == "hull_destroyed")
	check("stop effects", not events.is_modal_open() and econ.get_spirit_jade() == 0)
	g.import_state(initial)
	var original: Dictionary = v.config.duplicate(true)
	v.config.sinking.flood_capsize_threshold = 0.5
	v.config.sinking.flood_capsize_duration_sec = 2.0
	v.config.modes.standard.target_victory_day = 2
	v.config.climax_rewards = {"survive_spirit_jade": 2, "no_damage_bonus_spirit_jade": 3}
	for room in f.get_compartments():
		room.level = 50
	g._process(1)
	var partial: Dictionary = JSON.parse_string(JSON.stringify(g.export_state()))
	check("partial", v.capsize_timer == 1 and g.import_state(partial) and v.capsize_timer == 1)
	g._process(1)
	check("custom sink", v.end_reason == "capsized")
	g.import_state(initial)
	g.debug_final_day()
	check("custom target", c.day_index == 2)
	c.force_next_phase()
	c.advance(c.time_left)
	check("custom reward", econ.get_spirit_jade() == 5 and v.run_state == "victory")
	g.import_state(initial)
	g.debug_final_day()
	c.force_next_phase()
	h.apply_flood_damage(1)
	c.advance(c.time_left)
	check("custom base", econ.get_spirit_jade() == 2)
	v.config = original
	g.import_state(initial)
	g.debug_final_day()
	check("forecast", c.day_index == 9 and g._hud.get_weather_label_text().contains("终局大异变夜"))
	var ctl: BuildController = g._controller
	var crew: CrewSystem = g._crew
	econ.add_scrap(300, ScrapEconomy.REASON_EVENT)
	econ.add_spirit_jade(10)
	# 第 16 棒：6 列才解锁首同伴槽，先扩建两列再测同伴登船与形态保留。
	g._ops.apply_expand_deck(0, 3)
	g._ops.apply_expand_deck(0, 8)
	var cell := Vector2i(4, 8)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"reimu_yinyang_altar_1x1")
	check("signature", ctl.place_at(cell) and crew.get_captain_card().get("form_id", "") != "")
	check("companion", crew.recruit_companion(&"marisa"))
	var block: int = g._grid.get_occupant_id_at(cell)
	var jade := econ.get_spirit_jade()
	c.force_next_phase()
	check("stack wired", h.get_stat_modifier_stack().has_modifier(&"voyage", &"spawn_rate_multiplier"))
	var stacked := h.get_stat_modifier_stack().evaluate(1.0, &"spawn_rate_multiplier")
	h.remove_stat_modifiers_by_source(&"voyage")
	check("relative multiplier", is_equal_approx(stacked - h.get_stat_modifier_stack().evaluate(1.0, &"spawn_rate_multiplier"), 0.4))
	g._sync_voyage()
	check("final pressure", v.pressure(9) == 1.4 and g._hud.get_weather_label_text().contains("终局大异变夜"))
	c.advance(c.time_left)
	check("victory", v.run_state == "victory" and not c.is_running and g.voyage_ui.resume.visible)
	check("perfect", econ.get_spirit_jade() == jade + 2)
	var win: Dictionary = JSON.parse_string(JSON.stringify(g.export_state()))
	check("restore victory", g.import_state(win) and v.run_state == "victory" and not c.is_running)
	var hp := h.get_hull()
	var scrap := econ.get_scrap()
	g.continue_endless()
	check("continue", v.has_won_standard and v.voyage_mode == "endless" and c.day_index == 10 and c.phase == GameCycle.Phase.DAY)
	check("resources", hp == h.get_hull() and scrap == econ.get_scrap() and jade + 2 == econ.get_spirit_jade())
	check("crew + form", crew.is_onboard(&"marisa") and crew.get_captain_card().get("form_id", "") != "")
	check("block", block == g._grid.get_occupant_id_at(cell))
	check("curve", v.pressure(10) > 1 and v.pressure(12) > v.pressure(10) and v.pressure(99999) == v.config.endless_scaling.max_mult)
	for day in [10, 11, 12]:
		c.force_next_phase()
		check("night %d" % day, c.day_index == day and g._hud.peak_night == (day == 12))
		c.advance(c.time_left)
		c.force_next_phase()
	check("endless rewards", econ.get_spirit_jade() == jade + 4 and v.run_state == "running")
	var expected: Dictionary = v.export_state()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(g.export_state()))
	check("round trip", g.import_state(snap) and v.export_state() == expected)
	snap.erase("voyage")
	check("legacy", g.import_state(snap) and v.run_state == "running" and v.voyage_mode == "standard" and not v.has_won_standard)
	g.import_state(initial)
	g.debug_mode_switch()
	g.debug_final_day()
	c.force_next_phase()
	h.apply_flood_damage(1)
	c.advance(c.time_left)
	check("direct endless damaged", v.run_state == "running" and econ.get_spirit_jade() == 1 and not v.has_won_standard)
	c.force_next_phase()
	check("direct day ten", c.day_index == 10 and v.pressure(c.day_index) > 1)
	g.import_state(initial)
	g.debug_final_day()
	c.force_next_phase()
	h.apply_flood_damage(h.get_hull() - 1)
	for room in f.get_compartments():
		room.level = 90
	c.advance(c.time_left)
	check("fatal dawn beats victory", h.get_hull() == 0 and v.end_reason == "hull_destroyed" and econ.get_spirit_jade() == 0)
	var loss: Dictionary = g.export_state()
	check("restore loss", g.import_state(loss) and v.run_state == "game_over" and not c.is_running)
	var next: Node = g.session.make_new_voyage("standard", g.run_seed)
	g.free()
	add_child(next)
	c = next._cycle
	v = next.voyage
	h = next._hazards
	check("fresh cycle", c.day_index == 1 and c.is_running and c.phase == GameCycle.Phase.DAY)
	check("fresh voyage", v.run_state == "running" and not v.has_won_standard and v.end_reason == "" and v.capsize_timer == 0 and v.jade_earned == 0)
	check("fresh ship", h.get_hull() == h.get_hull_max() and next._economy.get_spirit_jade() == 0 and next.water_ratio() == 0)
	next.free()
	_probe_baton21b_voyage_compound(gallery_path)
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(gallery_path + suffix):
			DirAccess.remove_absolute(gallery_path + suffix)
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(int(failed != 0))


# 第 8 棒：排空首次获得名作的延迟奇观演出（与 test_baton5_artwork_selfcheck 同口径）。
func _drain_artwork_wonder(g: Node) -> void:
	var modal: ArtworkModal = g.get("_artwork_modal") as ArtworkModal
	if bool(g.get("_presentation_scheduled")):
		g.call("_deferred_present_wonder")
	if modal != null and modal.is_open():
		modal.close_all()


# 仅推进阶段，不模拟维修操作。每次取当前合法选项中净玉最高的一项，同分取首项。
func probe_economy(g: Node, prayer: bool, perfect: bool) -> void:
	var c: GameCycle = g._cycle
	var econ: ScrapEconomy = g._economy
	var ledger: Array = []
	var pre_final := 0
	g.set_auto_day_events_enabled(true)
	for day in range(1, 10):
		if day > 1:
			c.force_next_phase()
		resolve_best(g._event_system, ledger, day, g._hazards.get_hull(), perfect)
		if prayer:
			check("daily prayer", g.perform_day_prayer())
		else:
			g.perform_day_salvage()
			resolve_best(g._event_system, ledger, day, g._hazards.get_hull(), perfect)
			# 第 8 棒：首次名作解锁会经 call_deferred 打开奇观并进入交接过渡态；
			# 同步测试里手动排空该延迟调用并关闭，避免模态锁阻塞后续经济探针断言。
			_drain_artwork_wonder(g)
		if day == 9:
			pre_final = econ.get_spirit_jade()
		c.force_next_phase()
		if not perfect and g.voyage.climax(day):
			g._hazards.apply_flood_damage(1)
		c.advance(c.time_left)
	print("ECON prayer=", prayer, " perfect=", perfect, " before_final=", pre_final, " total=", econ.get_spirit_jade(), " ledger=", ledger)
	check("nine days", g.voyage.run_state == "victory" and g.voyage.survived_days == 9)
	check("climax income", g.voyage.jade_earned == (6 if perfect else 3))
	# 第 15b 棒：移除青铜梵钟前后不一致的奉纳玉增减并将卖血换玉纠偏为 -1 船体 + 差异化 1 天 Debuff。
	# 第 16 棒：新船体初始 4 / 上限曲线与修船 8 费改变受创路线事件可选集，无祈福路线收敛为 8+2/9+3（受创 8/9）；有祈福路线维持 14+2/15+3。
	# 第 24b 棒（制作人授权同步）：新增寒潮冻舱/浮木缠藻/鬼火灵潮后默认种子预报改变天气绑定打捞事件收益，无祈福路线同步为 6+2/7+3（受创 6/7）；有祈福路线维持 14+2/15+3。
	# 25d 授权同步：25a 合入 4 张新海况专属打捞事件后默认种子打捞顺序微调，无祈福路线回到 8+2/9+3；有祈福路线维持 14+2/15+3。
	# 第 27 棒同步：频道 A/B 解耦后非主线晨间自动弹窗回退 day_start 池，默认种子无祈福路线收敛为 7+2/8+3（受创 7/8）；有祈福路线维持 14+2/15+3。
	# 第 28A 棒同步：频道 A 双桶均衡 + 早期通用权重拉平后默认种子无祈福路线收敛为 6+2/7+3（受创 6/7）；有祈福路线维持 14+2/15+3。
	# 第 30E 棒解耦：将打捞池随机抽签所得奉纳玉与 9 日固定经济基线（祈福 9/0 + 主线里程碑 3 + 前两场高潮夜 4/2 + 终局夜 2/1）解耦，保留精确奉纳玉守恒校验（祈福路线仍严格等于 14+2/15+3）。
	var milestone_jade := 0
	var salvage_jade := 0
	for entry: Array in ledger:
		var card_id := String(entry[1])
		var delta := int(entry[2])
		if card_id.begins_with("milestone_"):
			milestone_jade += delta
		else:
			salvage_jade += delta
	var prayer_jade := 9 if prayer else 0
	var pre_climax_jade := 4 if perfect else 2
	var finale_jade := 2 if perfect else 1
	var expected_before := prayer_jade + milestone_jade + salvage_jade + pre_climax_jade
	var expected_after := expected_before + finale_jade
	check("nine-day milestone jade baseline", milestone_jade == 3)
	check("nine-day salvage jade scope", salvage_jade == 0 if prayer else salvage_jade >= 0)
	check("nine-day economy before and after finale",
		pre_final == expected_before and econ.get_spirit_jade() == expected_after)


func resolve_best(events: EventSystem, ledger: Array, day: int, current_hull: int = 10, perfect: bool = true) -> void:
	if not events.is_modal_open():
		return
	var best := -999
	var choice := &""
	var card := events.get_active_card()
	for option: Dictionary in card.options:
		if not option.unlocked:
			continue
		var value := 0
		var hull_delta := 0
		for effect: Dictionary in option.effects:
			if effect.type == "add_spirit_jade":
				value += int(effect.params.amount)
			elif effect.type == "modify_hull":
				hull_delta += int(effect.params.delta)
		if not perfect and hull_delta < 0 and current_hull + hull_delta <= 1:
			continue
		if value > best:
			best = value
			choice = option.id
	if choice == &"":
		for option: Dictionary in card.options:
			if option.unlocked:
				choice = option.id
				break
	if best != 0 and best != -999:
		ledger.append([day, card.id, best])
	check("resolve " + String(card.id), events.resolve_option(choice))

func _probe_baton21b_voyage_compound(gallery_base: String) -> void:
	var reg := WeatherCardRegistry.new()
	reg.load_from_file()
	var pol: Dictionary = reg.get_compound_policy()
	pol["probability_curve"] = {"12": 1.0}
	pol["cooldown_days"] = 0
	pol["repeat_pair_cooldown"] = 0
	reg.set_compound_policy_for_test(pol)
	var ws_std := WeatherSystem.new()
	ws_std.setup(null, null, reg, 20261219)
	ws_std.set_voyage_context("standard", 9, 3)
	ws_std.draw_forecast(12)
	check("21b standard voyage day 12 never draws secondary", ws_std.get_forecast_secondary_id() == &"")
	var ws_end := WeatherSystem.new()
	ws_end.setup(null, null, reg, 20261219)
	ws_end.set_voyage_context("endless", 9, 3)
	ws_end.draw_forecast(11)
	check("21b endless day 11 draws no secondary", ws_end.get_forecast_secondary_id() == &"")
	ws_end.draw_forecast(12)
	check("21b endless climax day 12 draws deterministic compound pair", ws_end.get_forecast_card_ids().size() == 2 and ws_end.get_forecast_secondary_id() != &"")
	ws_std.dispose()
	ws_end.dispose()
	var g: Node = load("res://scenes/m2_sandbox.tscn").instantiate()
	g.launch_seed = 20261219
	g.artwork_gallery_path = gallery_base + "_b21b"
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._cycle.day_index = 18
	g._sync_voyage()
	check("21b endless target/day climax qualification matches spec formula", g.voyage.target() == 9 and g.voyage.climax(12) and g.voyage.climax(18) and g.voyage.voyage_mode == "endless")
	g.free()
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(gallery_base + "_b21b" + suffix):
			DirAccess.remove_absolute(gallery_base + "_b21b" + suffix)
