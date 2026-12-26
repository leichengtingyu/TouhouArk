extends Node
## 第 28A 棒专项自检：
## 1) 频道 A 主线节点不占晨间位连播 + 早期通用权重拉平 + 双桶均衡与防连抽；
## 2) 3+ 人探查阶梯加权（全员最高权、缺人逐级衰减）+ .webp 事件插图放行；
## 3) 双人探查战术按钮区分 + 白昼应急道具持有可视化（无工坊亦可见，入夜可用）；
## 4) 羁绊层数值上限引擎（16 通道纯数据驱动 + 账本/徽章去黑盒透明）；
## 5) 角色悬停卡羁绊瘦身（1-2 行短名 + 超 4 项折叠 + 正负词条/进化完整）；
## 6) 10 核心冻结文件 + 4 套字库 + art_manifest + 事件总量 + SCHEMA_VERSION 零漂移。

const M2_SANDBOX_SCENE: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")
const CrewInfoText = preload("res://core/crew_info_text.gd")
const EventPoolBalancer = preload("res://core/event_pool_balancer.gd")

const FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "290c23ad8d56bd46c868f5c757db3922c178138a83bfdd1a3b8eda1bc1b647ec",
	"core/crew_traits.gd": "f800d9c9e1ae8f6296bd0dd8b0fbc1e8250e0493538dd654e706a96218b94810",
	"entities/hazards/hazard_manager.gd": "4dafa6b38bd7483f44b63cb366418f131189ac39220349134d7e82b770b623da",
	"core/scrap_economy.gd": "9952209c321aef44259e843243ef220bf67a757bc1c20322d4631103376df97a",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "04b431aad36c1bc7956e0d23f4935df4de8eecf619583769c9cc6c7bb5df1e98",
	"core/artwork_spatial_rules.gd": "24494f16de7abcf6d50c398d01ab2ec5ffab6690eeae62c691cf6b400f39875c",
	"data/artworks/artwork_cards.json": "e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb",
	"data/artworks/artwork_spatial_rules.json": "c45d1470ab72719677dac6c07f6be7841d53a069400f915828084baabc9c4d6f",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

const FONT_SHA: Dictionary = {
	"assets/fonts/touhouark_kai_medium.ttf": "83373cc83978e0074ebc916c94ca2b8a76840f63cf39d38755c9e1268b5e0d63",
	"assets/fonts/touhouark_serif_bold.otf": "98a76a383da5e5e98afa4b2b20f78bc270a7a873eb101423b4b62b791b301818",
	"assets/fonts/touhouark_serif_regular.otf": "2b85426add557548488b57fcc9c71d4940d05f61bfda971fd992fd6c28c0adf2",
	"assets/fonts/touhouark_serif_semibold.otf": "1337d6948206d6cb655c95c0d5ecc9719418b85edbc332988c0a295951eeeb08",
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton28a timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _spawn_sandbox(auto_day: bool = false) -> Node:
	var g: Node = M2_SANDBOX_SCENE.instantiate()
	g.set("artwork_gallery_path", "user://_test_isolated/baton28a_gallery_%d.json" % Time.get_ticks_usec())
	g.set("guest_chronicle_path", "user://_test_isolated/baton28a_guest_%d.json" % Time.get_ticks_usec())
	add_child(g)
	g.set_auto_day_events_enabled(auto_day)
	return g


func _cleanup_sandbox(g: Node) -> void:
	if g != null and is_instance_valid(g):
		g.queue_free()


func _run() -> void:
	await _test_channel_a_chaining_weights_and_balancer()
	await _test_multi_crew_dispatch_and_webp()
	await _test_tactical_buttons_and_daytime_emergency_items()
	await _test_synergy_caps_engine()
	await _test_crew_hover_slimming()
	_test_redlines()

	print("=== BATON 28A SUMMARY: passed=%d failed=%d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_channel_a_chaining_weights_and_balancer() -> void:
	# 1) 早期核心通用卡权重拉平核验（daily_life.json & sea_phenomena.json 均在 24..35 均衡档）
	var weights_ok: bool = true
	for rel_p: String in ["res://data/events/day_start/daily_life.json", "res://data/events/day_start/sea_phenomena.json"]:
		var d: Dictionary = ConfigLoader.load_dict(rel_p)
		for c_v: Variant in (d.get("cards", []) as Array):
			if c_v is Dictionary:
				var w: int = int((c_v as Dictionary).get("weight", 0))
				if w < 24 or w > 40:
					weights_ok = false
	_check("A1: day_start 核心通用卡权重已拉平至均衡档（24..40）", weights_ok)

	# 2) 主线节点不占晨间位 + 关闭后自动连播今日 day_start（D2 实机沙盒验证）
	var g: Node = _spawn_sandbox(true)
	await get_tree().process_frame
	var es: EventSystem = g.get_event_system()
	var cycle: GameCycle = g._cycle
	cycle.day_index = 2
	es.on_day_started(2)
	var d2_story: Dictionary = es.try_trigger_day_start(g.build_event_context())
	_check("A2: D2 主线节点必定触发且不消耗 day_start 晨间配额（auto_popups_today=%d）" % es.get_auto_popups_today(),
		not d2_story.is_empty() and str(d2_story.get("pool", "")) == EventCardRegistry.POOL_MILESTONE
		and bool(d2_story.get("is_story_milestone", false)) and es.get_auto_popups_today() == 0)

	# 关闭主线节点后，m2_sandbox 通过 call_deferred 自动连播今日 day_start 卡
	var first_opt_id: StringName = StringName(str((d2_story["options"][0] as Dictionary).get("id", "")))
	es.resolve_option(first_opt_id, g.build_event_context())
	await get_tree().process_frame
	await get_tree().process_frame
	var chained_card: Dictionary = es.get_active_card()
	_check("A3: D2 主线节点关闭后自动连播今日 day_start 卡且配额变为 1（pool=%s, auto=%d）" % [
		str(chained_card.get("pool", "")), es.get_auto_popups_today()
	], es.is_modal_open() and str(chained_card.get("pool", "")) == EventCardRegistry.POOL_DAY_START and es.get_auto_popups_today() == 1)

	# 关闭连播卡后，同日不再重弹
	es.close_modal_without_option()
	await get_tree().process_frame
	var d2_third: Dictionary = es.try_trigger_day_start(g.build_event_context())
	_check("A4: 主线+晨间连播完成后同日不再重复弹出", d2_third.is_empty() and not es.is_modal_open())

	# 非主线日（D3）仍保持每日仅 1 弹
	cycle.day_index = 3
	es.on_day_started(3)
	var d3_first: Dictionary = es.try_trigger_day_start(g.build_event_context())
	es.close_modal_without_option()
	await get_tree().process_frame
	var d3_second: Dictionary = es.try_trigger_day_start(g.build_event_context())
	_check("A5: 非主线日 D3 保持每日 1 次 day_start 且关闭后不连播",
		str(d3_first.get("pool", "")) == EventCardRegistry.POOL_DAY_START and d3_second.is_empty() and not es.is_modal_open())

	# 3) 双桶均衡与防连抽（EventPoolBalancer + EventSystem 老存档兼容）
	var ship_card: Dictionary = {
		"id": "bal_ship_daily", "pool": "day_start", "priority": 15, "weight": 35,
		"conditions": [{"type": "crew_onboard", "params": {"card_id": "reimu"}}],
	}
	var sea_card: Dictionary = {
		"id": "bal_sea_enc", "pool": "day_start", "priority": 15, "weight": 35,
		"conditions": [{"type": "crew_not_onboard", "params": {"card_id": "cirno"}}],
	}
	var gen_card: Dictionary = {
		"id": "bal_general", "pool": "day_start", "priority": 15, "weight": 35,
		"conditions": [],
	}
	_check("A6: EventPoolBalancer 按 conditions 自动三桶归类正确",
		EventPoolBalancer.classify_day_start_bucket(ship_card) == EventPoolBalancer.BUCKET_SHIP_DAILY
		and EventPoolBalancer.classify_day_start_bucket(sea_card) == EventPoolBalancer.BUCKET_SEA_ENCOUNTER
		and EventPoolBalancer.classify_day_start_bucket(gen_card) == EventPoolBalancer.BUCKET_GENERAL)

	# 连续 2 天命中船上日常桶后，第 3 天强制切至海上偶遇桶
	var forced_switch: Dictionary = EventPoolBalancer.pick_balanced_day_start(
		[ship_card, sea_card], EventPoolBalancer.BUCKET_SHIP_DAILY, 2, EventSystem.create_domain_rng(123, 3, "bal")
	)
	_check("A7: 连续 2 天同桶后第 3 天强制切桶（防连抽）",
		str(forced_switch.get("bucket", "")) == EventPoolBalancer.BUCKET_SEA_ENCOUNTER
		and int(forced_switch.get("streak", 0)) == 1)

	# 100 次独立抽样验证两桶均能稳定命中
	var hit_ship: int = 0
	var hit_sea: int = 0
	for seed_i: int in range(100):
		var r: Dictionary = EventPoolBalancer.pick_balanced_day_start(
			[ship_card, sea_card], "", 0, EventSystem.create_domain_rng(1000 + seed_i, 1, "bal50")
		)
		if str(r.get("bucket", "")) == EventPoolBalancer.BUCKET_SHIP_DAILY:
			hit_ship += 1
		else:
			hit_sea += 1
	_check("A8: 双桶 50/50 抽样均衡（ship=%d, sea=%d）" % [hit_ship, hit_sea], hit_ship >= 30 and hit_sea >= 30)

	# 老存档缺省新字段无损读档
	var st_old: Dictionary = es.export_state()
	st_old.erase("story_milestone_triggered_today")
	st_old.erase("day_start_last_bucket")
	st_old.erase("day_start_bucket_streak")
	es.import_state(st_old)
	_check("A9: 老存档缺省双桶/主线字段安全初始化",
		es.get_day_start_last_bucket() == "" and es.get_day_start_bucket_streak() == 0)

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_multi_crew_dispatch_and_webp() -> void:
	var g: Node = _spawn_sandbox(false)
	await get_tree().process_frame
	var es: EventSystem = g.get_event_system()
	var reg: EventCardRegistry = es.get_registry()
	var crew: CrewSystem = g._crew

	# 注册 3 人卡与 4 人卡，验证 EventCardRegistry 放行 size() >= 2
	var card_3p: Dictionary = {
		"id": "test_dispatch_trio_28a", "pool": "dispatch_duo", "priority": 0, "weight": 26,
		"cooldown_days": 2, "title": "三人探查", "body": "测试三人探查",
		"dispatch_crew_ids": ["alice", "marisa", "patchouli"],
		"options": [
			{"id": "a", "label": "确认", "effects": [{"type": "emit_toast", "params": {"message": "ok"}}]},
			{"id": "b", "label": "离开", "effects": [{"type": "emit_toast", "params": {"message": "bye"}}]},
		],
	}
	var card_4p: Dictionary = {
		"id": "test_dispatch_quad_28a", "pool": "dispatch_duo", "priority": 0, "weight": 26,
		"cooldown_days": 2, "title": "四人探查", "body": "测试四人探查",
		"dispatch_crew_ids": ["alice", "marisa", "patchouli", "sakuya"],
		"options": [
			{"id": "a", "label": "确认", "effects": [{"type": "emit_toast", "params": {"message": "ok"}}]},
			{"id": "b", "label": "离开", "effects": [{"type": "emit_toast", "params": {"message": "bye"}}]},
		],
	}
	_check("B1: EventCardRegistry 放行 3 人与 4 人 dispatch_crew_ids 卡",
		reg.register_card_for_test(card_3p) and reg.register_card_for_test(card_4p))

	# 验证 4 人卡严格单调递增：仅派出者(0/3) < 缺2人(1/3) < 缺1人(2/3) < 全员在船(3/3)
	crew.unlock_all_slots()
	crew.recruit_companion(&"alice")
	var ctx: Dictionary = g.build_event_context()
	ctx["dispatch_pool_ids"] = [EventCardRegistry.POOL_DISPATCH_DUO]
	ctx["dispatch_preferred_pools"] = [EventCardRegistry.POOL_DISPATCH_DUO]
	ctx["dispatch_duo_base_weight_mult"] = 1.0
	ctx["dispatch_duo_both_weight_mult"] = 4.5

	var w0: float = _find_dispatch_weight(es.get_dispatch_candidates(&"alice", ctx), &"test_dispatch_quad_28a")
	crew.recruit_companion(&"marisa")
	var w1: float = _find_dispatch_weight(es.get_dispatch_candidates(&"alice", ctx), &"test_dispatch_quad_28a")
	crew.recruit_companion(&"patchouli")
	var w2: float = _find_dispatch_weight(es.get_dispatch_candidates(&"alice", ctx), &"test_dispatch_quad_28a")
	var w3_trio: float = _find_dispatch_weight(es.get_dispatch_candidates(&"alice", ctx), &"test_dispatch_trio_28a")
	crew.recruit_companion(&"sakuya")
	var w3: float = _find_dispatch_weight(es.get_dispatch_candidates(&"alice", ctx), &"test_dispatch_quad_28a")
	_check("B2: 4 人探查权重严格单调递增（0/3=%.1f < 1/3=%.1f < 2/3=%.1f < 3/3=%.1f）" % [w0, w1, w2, w3],
		w0 > 0.0 and w0 < w1 and w1 < w2 and w2 < w3 and is_equal_approx(w3, w3_trio))

	# 验证 .webp 事件插图与子目录枚举支持
	var modal: EventModal = g._hud.get_event_modal()
	var tmp_root: String = "user://_test_isolated/baton28a_webp_check"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tmp_root + "/sea_encounters"))
	var fake_webp: String = ProjectSettings.globalize_path(tmp_root + "/sea_encounters/evt_test_28a_sub.webp")
	var wf := FileAccess.open(fake_webp, FileAccess.WRITE)
	if wf != null:
		wf.store_buffer(PackedByteArray([0x52, 0x49, 0x46, 0x46]))
		wf.close()
	var idx: Dictionary = modal.rebuild_illustration_index(tmp_root)
	var webp_ok: bool = EventModal.ALLOWED_IMAGE_EXTS.has("webp") and EventModal.ALLOWED_IMAGE_EXTS.has("png") \
		and idx.has("evt_test_28a_sub") and str(idx.get("evt_test_28a_sub", "")).ends_with(".webp")
	DirAccess.remove_absolute(fake_webp)
	modal.rebuild_illustration_index()
	_check("B3: EventModal 放行 .webp 与子目录事件插图索引", webp_ok)

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _find_dispatch_weight(cands: Array[Dictionary], target_id: StringName) -> float:
	for c: Dictionary in cands:
		if StringName(str(c.get("id", ""))) == target_id:
			return float(c.get("dispatch_weight", 0.0))
	return 0.0


func _test_tactical_buttons_and_daytime_emergency_items() -> void:
	var g: Node = _spawn_sandbox(false)
	await get_tree().process_frame
	var es: EventSystem = g.get_event_system()
	var crew: CrewSystem = g._crew
	var dispatch: CrewDispatchSystem = g._dispatch
	var eis: EmergencyItemSystem = g.emergency_items
	var emergency_bar: HudEmergencyBar = g.emergency_bar
	var modal: EventModal = g._hud.get_event_modal()

	# 0 持有时白昼隐藏
	_check("C1: 0 持有应急道具时白昼道具栏隐藏", not emergency_bar.visible)

	# 触发双人探查并检查 2 个战术按钮区分前缀
	crew.unlock_all_slots()
	crew.recruit_companion(&"alice")
	es.set_duo_dispatch_pity_count(1)
	g._weather.override_forecast(&"thunderstorm")
	var inv: Dictionary = dispatch.try_dispatch(&"alice", CrewDispatchSystem.STATION_INVESTIGATION)
	await get_tree().process_frame
	var btn_a: Button = modal.get_option_button(&"duo_loot_emergency")
	var btn_b: Button = modal.get_option_button(&"duo_loot_treasure")
	_check("C2: 双人探查生成 2 个视觉区分的战术按钮（含【应急整备】/【稀缺珍宝】）",
		bool(inv.get("ok", false)) and btn_a != null and btn_b != null
		and btn_a.text.contains("【应急整备】") and btn_b.text.contains("【稀缺珍宝】"))

	# 选路线 A 获得应急道具后，无工坊（T1/T2）在白昼立即可见且只读禁用
	es.resolve_option(&"duo_loot_emergency")
	await get_tree().process_frame
	var day_slot: Button = emergency_bar.get_slot_button("copper_fuse")
	_check("C3: T1/T2 无工坊下获得道具后白昼立即可见持有数且按钮为只读态",
		not eis.has_active_workshop() and eis.get_count("copper_fuse") == 1
		and emergency_bar.visible and day_slot != null and day_slot.visible and day_slot.disabled)

	# 入夜无缝切换为可点击使用态
	g._cycle.phase = GameCycle.Phase.NIGHT
	emergency_bar.set_phase(GameCycle.Phase.NIGHT)
	await get_tree().process_frame
	var night_enabled: bool = emergency_bar.visible and day_slot != null and day_slot.visible and not day_slot.disabled
	var sources: Array[Vector2i] = g._flood.get_power_source_cells()
	if not sources.is_empty():
		g._flood.trip_source(sources[0])
	var use_res: Dictionary = eis.use_item("copper_fuse")
	_check("C4: 入夜无缝切换为可点击使用态且成功消耗", night_enabled and bool(use_res.get("ok", false)) and eis.get_count("copper_fuse") == 0)

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_synergy_caps_engine() -> void:
	# 1) data/synergy_caps.json 完整声明 16 条羁绊上限通道
	var caps_cfg: Dictionary = ConfigLoader.load_dict("res://data/synergy_caps.json")
	var caps_dict: Dictionary = caps_cfg.get("caps", {}) as Dictionary
	_check("D1: data/synergy_caps.json 完整声明 16 条羁绊层上限通道（实际=%d）" % caps_dict.size(), caps_dict.size() == 16)

	var g: Node = _spawn_sandbox(false)
	await get_tree().process_frame
	var crew: CrewSystem = g._crew
	var syn: SynergySystem = crew.synergies
	var flood: FloodSystem = g._flood
	var stack: ModifierStack = flood.get_stat_modifier_stack()

	# 2) 未超限时净值原样生效且不写补偿修饰器
	crew.unlock_all_slots()
	crew.recruit_companion(&"marisa")
	crew.refresh_forms()
	var uncapped_rep: float = stack.evaluate(1.0, &"crew.repair_speed")
	_check("D2: 未超限时羁绊净值原样生效且不写补偿源（rep=%.3f）" % uncapped_rep,
		uncapped_rep > 1.0 and not syn.is_stat_capped("crew.repair_speed"))

	# 3) 注入测试羁绊把 crew.repair_speed (MULT) 叠到 +0.25（超上限 +0.15）与 power_trip_threshold_pct (ADD) 叠到 +16.0（超上限 +10.0）
	syn.cards.append({
		"id": "test_cap_overflow_28a", "name": "测试超限羁绊", "match_type": "crew_pair",
		"required_crew_ids": ["reimu", "marisa"], "scope": "ship", "night_only": false,
		"tiers": [{"count": 2, "summary": "超限测试", "modifiers": [
			{"stat_key": "crew.repair_speed", "op": "MULT", "value": 0.25},
			{"stat_key": "power_trip_threshold_pct", "op": "ADD", "value": 16.0},
		]}],
	})
	var base_rep_no_syn: float = 1.0
	var base_trip_no_syn: float = 0.0
	syn.clear_effects()
	base_rep_no_syn = stack.evaluate(1.0, &"crew.repair_speed")
	base_trip_no_syn = stack.evaluate(0.0, &"power_trip_threshold_pct")

	syn.rebuild(crew.get_registry(), [&"reimu", &"marisa"], flood, g._ops.physics, true)
	var capped_rep: float = stack.evaluate(1.0, &"crew.repair_speed")
	var capped_trip: float = stack.evaluate(0.0, &"power_trip_threshold_pct")
	_check("D3: 超限时羁绊层精确钳在上限（rep=%.3f exp=%.3f, trip=%.2f exp=%.2f）" % [
		capped_rep, base_rep_no_syn + 0.15, capped_trip, base_trip_no_syn + 10.0
	], is_equal_approx(capped_rep, base_rep_no_syn + 0.15)
		and is_equal_approx(capped_trip, base_trip_no_syn + 10.0)
		and syn.is_stat_capped("crew.repair_speed")
		and syn.is_stat_capped("power_trip_threshold_pct"))

	# 4) 去黑盒透明：徽章 tooltip 与账本行明示「（羁绊加成已达上限）」
	var badges_ui: SynergyBadges = g._hud.get_crew_strip().badges
	badges_ui.refresh(syn.badges, 600.0)
	var badge_has_cap_hint: bool = false
	for child: Node in badges_ui.get_children():
		if child is Label and (child as Label).tooltip_text.contains("羁绊加成已达上限"):
			badge_has_cap_hint = true
	var ledger: Node = g._ledger
	var ledger_rows: Array = ledger.call("_collect_rows") as Array if ledger != null and ledger.has_method("_collect_rows") else []
	var ledger_has_cap_hint: bool = false
	for row_v: Variant in ledger_rows:
		if row_v is Dictionary and str((row_v as Dictionary).get("detail", "")).contains("羁绊加成已达上限"):
			ledger_has_cap_hint = true
	_check("D4: 羁绊徽章与船况账本均透明标注（羁绊加成已达上限）", badge_has_cap_hint and ledger_has_cap_hint)

	# 5) 清空后无任何 synergy:__cap__ 残留
	syn.clear_effects()
	var after_clear_rep: float = stack.evaluate(1.0, &"crew.repair_speed")
	var after_clear_trip: float = stack.evaluate(0.0, &"power_trip_threshold_pct")
	_check("D5: clear_effects 后补偿修饰器完全清除零残留",
		is_equal_approx(after_clear_rep, base_rep_no_syn)
		and is_equal_approx(after_clear_trip, base_trip_no_syn)
		and syn.get_capped_stats().is_empty())

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_crew_hover_slimming() -> void:
	var g: Node = _spawn_sandbox(false)
	await get_tree().process_frame
	var crew: CrewSystem = g._crew
	crew.unlock_all_slots()
	crew.recruit_companion(&"marisa")
	crew.refresh_forms()

	# 灵梦（已激活最初主角 + 多条未激活羁绊）悬停文案瘦身检查；蕾米莉亚（>4 条未激活羁绊）折叠保底检查
	var reimu_card: Dictionary = crew.get_registry().get_card(&"reimu")
	var reimu_form: Dictionary = crew.forms.cards.get(&"reimu", {}) as Dictionary
	var syn_lines: PackedStringArray = CrewInfoText.format_compact_synergy_lines(reimu_card, crew, 4)
	var remilia_card: Dictionary = crew.get_registry().get_card(&"remilia")
	var remilia_syn_lines: PackedStringArray = CrewInfoText.format_compact_synergy_lines(remilia_card, crew, 4)
	var tip: String = CrewInfoText.build_character_tooltip(reimu_card, reimu_form, Callable(), "当前职责：跟随全局", crew)
	_check("E1: 多羁绊角色悬停羁绊区收敛为紧凑 1–2 行（实际=%d 行）" % syn_lines.size(),
		syn_lines.size() >= 1 and syn_lines.size() <= 2 and syn_lines[0].begins_with("已激活羁绊："))
	_check("E2: 未激活羁绊超过 4 条时自动折叠（详见羁绊栏）",
		not remilia_syn_lines.is_empty() and remilia_syn_lines[remilia_syn_lines.size() - 1].contains("详见羁绊栏"))
	_check("E3: 悬停卡完整保留角色全名、专属进化与固有词条明细",
		tip.contains(str(reimu_card.get("name", "")))
		and tip.contains("专属进化")
		and tip.contains("固有词条："))

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_redlines() -> void:
	var frozen_ok: bool = true
	for rel: String in FROZEN_SHA.keys():
		var actual: String = FileAccess.get_sha256("res://" + rel)
		if actual != str(FROZEN_SHA[rel]):
			printerr("FROZEN DRIFT: %s expected=%s actual=%s" % [rel, str(FROZEN_SHA[rel]), actual])
			frozen_ok = false
	_check("R1: 10 个核心冻结文件 SHA256 零漂移", frozen_ok)

	var font_ok: bool = true
	for rel_f: String in FONT_SHA.keys():
		var actual_f: String = FileAccess.get_sha256("res://" + rel_f)
		if actual_f != str(FONT_SHA[rel_f]):
			printerr("FONT DRIFT: %s expected=%s actual=%s" % [rel_f, str(FONT_SHA[rel_f]), actual_f])
			font_ok = false
	_check("R2: 4 套子集字体 SHA256 零漂移", font_ok)

	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	var sp_cnt: int = (manifest.get("sprites", {}) as Dictionary).size()
	var ill_cnt: int = (manifest.get("event_illustrations", {}) as Dictionary).size()
	_check("R3: art_manifest.json 升级为 sprites=247, event_illustrations=315（实际 %d/%d）" % [sp_cnt, ill_cnt],
		sp_cnt == 247 and ill_cnt == 315)

	var load_res: Dictionary = CardLoader.load_card_entries("res://data/events")
	var files_cnt: int = (load_res.get("files_loaded", []) as Array).size()
	var cards_cnt: int = (load_res.get("cards", []) as Array).size()
	_check("R4: data/events/ 升级为 232 文件 / 333 卡（实际 %d/%d）" % [files_cnt, cards_cnt],
		files_cnt == 232 and cards_cnt == 333)

	_check("R5: SaveManager.SCHEMA_VERSION 维持为 1", SaveManagerScript.SCHEMA_VERSION == 1)
