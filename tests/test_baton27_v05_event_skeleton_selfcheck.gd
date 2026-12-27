extends Node
## 第 27 棒专项自检：事件四频道重构（频道 A/B 解耦 + 舷边候船 3 选 1）、
## 频道 D 双人探查方案 B 保底 + 做法 2 战术二选一（含 T1/T2 无工坊应急道具可用）、
## v0.4 事件新条件/新效果芯片与红线零漂移门禁。

const M2_SANDBOX_SCENE: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const SaveManagerScript = preload("res://core/save_manager.gd")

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
	"assets/fonts/touhouark_kai_medium.ttf": "a0bcca945b6303c15ebf448499692642ecb8fec92b993eb923662bdd1904e8fc",
	"assets/fonts/touhouark_serif_bold.otf": "35ed48a1bf37bb7c99890e48a51bf03d02f4bc27130eb33b1aaf917f8d55fb29",
	"assets/fonts/touhouark_serif_regular.otf": "8fed10e29a8550ba3911d2037c3378e807531417b2b5c34805dd473cef596d8b",
	"assets/fonts/touhouark_serif_semibold.otf": "85d64139053788600e06e8fb9e6138e42c970c1b0c3440b029835a2d7da7c94e",
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton27 timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _sha256_file(res_path: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	ctx.update(f.get_buffer(f.get_length()))
	f.close()
	return ctx.finish().hex_encode()


func _spawn_sandbox() -> Node:
	var g: Node = M2_SANDBOX_SCENE.instantiate()
	g.set("auto_day_events_enabled", false)
	g.set("artwork_gallery_path", "user://_test_isolated/baton27_gallery_%d.json" % Time.get_ticks_usec())
	g.set("guest_chronicle_path", "user://_test_isolated/baton27_guest_%d.json" % Time.get_ticks_usec())
	add_child(g)
	return g


func _cleanup_sandbox(g: Node) -> void:
	if g != null and is_instance_valid(g):
		g.queue_free()


func _run() -> void:
	await _test_channel_a_b_decoupling_and_dockside()
	await _test_dockside_full_crew_ux_and_save_compat()
	await _test_channel_d_duo_pity_and_tactical_loot()
	await _test_v04_event_chips()
	_test_redlines()

	print("=== BATON 27 SUMMARY: passed=%d failed=%d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_channel_a_b_decoupling_and_dockside() -> void:
	var g: Node = _spawn_sandbox()
	await get_tree().process_frame
	var es: EventSystem = g.get_event_system()
	var crew: CrewSystem = g._crew

	# 1) D2 主线剧情日（priority=100, 无 recruit_crew）仍独占晨间自动弹窗
	var d2: Dictionary = es.try_trigger_day_start({"day": 2, "deck_cells": 24, "scrap": 50, "spirit_jade": 5})
	_check("A1: D2 主线剧情日仍由频道 A 晨间自动弹出",
		not d2.is_empty() and str(d2.get("pool", "")) == EventCardRegistry.POOL_MILESTONE and not EventSystem._card_has_recruit_effect(d2))
	es.close_modal_without_option()

	# 2) D3/D4 有招募候选时，频道 A 晨间自动弹窗跳过招募、稳出 day_start
	for d_check: int in [3, 4]:
		var card: Dictionary = es.try_trigger_day_start({"day": d_check, "deck_cells": 24, "scrap": 50, "spirit_jade": 5})
		_check("A2: D%d 晨间自动弹窗跳过招募卡，回退 day_start（实际 pool=%s, id=%s）" % [
			d_check, str(card.get("pool", "")), str(card.get("id", ""))
		], not card.is_empty() and str(card.get("pool", "")) == EventCardRegistry.POOL_DAY_START and not EventSystem._card_has_recruit_effect(card))
		es.close_modal_without_option()

	# 3) D5 主线剧情日仍独占晨间自动弹窗，随后 D6 跳过招募稳出 day_start，D9 主线剧情日仍独占晨间自动弹窗
	var d5: Dictionary = es.try_trigger_day_start({"day": 5, "deck_cells": 24, "scrap": 50, "spirit_jade": 5})
	_check("A3: D5 主线剧情日仍独占晨间自动弹窗",
		not d5.is_empty() and str(d5.get("pool", "")) == EventCardRegistry.POOL_MILESTONE and not EventSystem._card_has_recruit_effect(d5))
	es.close_modal_without_option()
	var d6: Dictionary = es.try_trigger_day_start({"day": 6, "deck_cells": 24, "scrap": 50, "spirit_jade": 5})
	_check("A2b: D6 晨间自动弹窗跳过招募卡，回退 day_start（实际 pool=%s, id=%s）" % [
		str(d6.get("pool", "")), str(d6.get("id", ""))
	], not d6.is_empty() and str(d6.get("pool", "")) == EventCardRegistry.POOL_DAY_START and not EventSystem._card_has_recruit_effect(d6))
	es.close_modal_without_option()
	var d9: Dictionary = es.try_trigger_day_start({"day": 9, "deck_cells": 24, "scrap": 50, "spirit_jade": 5})
	_check("A4: D9 主线剧情日仍独占晨间自动弹窗",
		not d9.is_empty() and str(d9.get("pool", "")) == EventCardRegistry.POOL_MILESTONE and not EventSystem._card_has_recruit_effect(d9))
	es.close_modal_without_option()

	# 4) D7 非蕾米船长局：85 档蕾米至多占 1 席，其余席位正常从 80 档抽选（不垄断清场），且含亲和席位
	es.on_day_started(7)
	var ctx_d7: Dictionary = {"day": 7, "deck_cells": 30, "scrap": 60, "spirit_jade": 5, "crew": crew}
	var cands_d7: Array[StringName] = es.get_dockside_candidate_ids(ctx_d7)
	var count_85: int = 0
	var count_80: int = 0
	var has_affinity: bool = false
	for cid: StringName in cands_d7:
		var c: Dictionary = es.get_registry().get_card(cid)
		var p: int = int(c.get("priority", 0))
		if p >= 85:
			count_85 += 1
		elif p == 80:
			count_80 += 1
		if es._is_card_affinity_match(c, es._build_eval_context(7, ctx_d7)):
			has_affinity = true
	_check("B1: D7 候船名单严格产出 3 席，85 档至多占 1 席且 80 档不被清场（85=%d, 80=%d）" % [count_85, count_80],
		cands_d7.size() == 3 and count_85 == 1 and count_80 == 2)
	_check("B2: D7 候船名单含至少 1 席与在船船长羁绊/标签亲和候选", has_affinity)

	# 5) 同日反复开关候船名单确定性锁存（绝不重抽）
	var cands_d7_again: Array[StringName] = es.get_dockside_candidate_ids(ctx_d7)
	_check("B3: 同日重复查询候船名单完全一致", cands_d7_again == cands_d7)

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_dockside_full_crew_ux_and_save_compat() -> void:
	var g: Node = _spawn_sandbox()
	await get_tree().process_frame
	var es: EventSystem = g.get_event_system()
	var crew: CrewSystem = g._crew
	var econ: ScrapEconomy = g._economy
	var hud: CanvasLayer = g._hud
	var day_actions: HudDayActions = hud.get_day_actions()
	var modal: EventModal = hud.get_event_modal()

	# 切到 D3，给足资源并招满当前编制（确保 free_slots == 0）
	g._cycle.day_index = 3
	es.on_day_started(3)
	econ.add_scrap(100, &"test")
	econ.add_spirit_jade(10, &"test")
	# 填满所有当前已解锁同伴位
	var guard: int = 0
	for card_d: Dictionary in crew.get_registry().get_all_cards():
		var card_id: StringName = StringName(str(card_d.get("id", "")))
		if not crew.has_free_crew_slot() or guard > 10:
			break
		if card_id != &"" and card_id != crew.get_captain_id() and crew.can_recruit_companion(card_id):
			crew.recruit_companion(card_id)
			guard += 1
	_check("B4: 成功构造满编场景（free_slots == 0）", crew.get_free_crew_slots() == 0)

	g._refresh_day_actions_ui()
	await get_tree().process_frame
	var dock_btn: Button = day_actions.get_dockside_button()
	var ds: Dictionary = g.get_dockside_status()
	_check("B5: 满编时舷边候船入口按钮常亮可点且文案含「满编」（text=%s, disabled=%s）" % [dock_btn.text, str(dock_btn.disabled)],
		dock_btn != null and dock_btn.visible and not dock_btn.disabled and dock_btn.text.contains("满编"))

	# 打开第一段名录页：校验满编差额列数文案准确
	var roster_snap: Dictionary = g.request_dockside_recruitment()
	await get_tree().process_frame
	var expected_cols: int = int(ds.get("cols_to_next_slot", 0))
	var roster_body: String = str(roster_snap.get("body", ""))
	_check("B6: 第一段候船名录页展示精确差额列数提示（need=%d, body=%s）" % [expected_cols, roster_body],
		str(roster_snap.get("source", "")) == "dockside_roster" and roster_body.contains("再扩建 %d 列甲板" % expected_cols))

	# 点选第一位候选人进入第二段 800x450 CG 页
	var cands_before: Array[StringName] = es.get_dockside_candidate_ids(g.build_event_context())
	var first_cid: StringName = cands_before[0]
	var pick_opt_id: StringName = StringName(EventSystem.DOCKSIDE_OPT_PICK_PREFIX + String(first_cid))
	var pick_ok: bool = es.resolve_option(pick_opt_id, g.build_event_context())
	await get_tree().process_frame
	var active_stage2: Dictionary = es.get_active_card()
	var recruit_opt_disabled_with_hint: bool = false
	for opt_v: Variant in (active_stage2.get("options", []) as Array):
		if opt_v is Dictionary:
			var opt: Dictionary = opt_v as Dictionary
			for eff_v: Variant in (opt.get("effects", []) as Array):
				if eff_v is Dictionary and str((eff_v as Dictionary).get("type", "")) == EventCardRegistry.EFF_RECRUIT:
					if not bool(opt.get("unlocked", true)) and str(opt.get("label", "")).contains("再扩建 %d 列甲板" % expected_cols):
						recruit_opt_disabled_with_hint = true
	_check("B7: 第二段单人登船 CG 页正常展开，满编招募按钮禁用并带精确列数差额提示",
		pick_ok and str(active_stage2.get("source", "")) == "dockside_candidate"
		and modal.visible and recruit_opt_disabled_with_hint)

	# 点击「返回候船名录」：零冷却、零旗标、候选人不移出
	var flags_before: Dictionary = es.get_flags()
	var back_ok: bool = es.resolve_option(EventSystem.DOCKSIDE_OPT_BACK, g.build_event_context())
	var leave_ok: bool = es.resolve_option(EventSystem.DOCKSIDE_OPT_LEAVE, g.build_event_context())
	var cands_after_browse: Array[StringName] = es.get_dockside_candidate_ids(g.build_event_context())
	var cd_dict: Dictionary = es.get("_cooldown_until_day") as Dictionary
	_check("B8: 返回候船名录与暂先离开零冷却、零旗标、候选人不移出",
		back_ok and leave_ok and not es.is_modal_open()
		and cands_after_browse == cands_before
		and not cd_dict.has(String(first_cid))
		and es.get_flags() == flags_before
		and not es.is_dockside_recruited_today())

	# 同日扩建/解锁空位后再次打开可成功招募
	crew.unlock_all_slots()
	g._refresh_day_actions_ui()
	_check("B9: 同日解锁新席位后入口按钮立即转为可招募态（text=%s）" % dock_btn.text,
		dock_btn.text.contains("(%d)" % cands_before.size()))
	g.request_dockside_recruitment()
	es.resolve_option(pick_opt_id, g.build_event_context())
	var stage2_unlocked: Dictionary = es.get_active_card()
	var recruit_opt_id: StringName = &""
	for opt_v2: Variant in (stage2_unlocked.get("options", []) as Array):
		if opt_v2 is Dictionary:
			var opt2: Dictionary = opt_v2 as Dictionary
			for eff_v2: Variant in (opt2.get("effects", []) as Array):
				if eff_v2 is Dictionary and str((eff_v2 as Dictionary).get("type", "")) == EventCardRegistry.EFF_RECRUIT:
					recruit_opt_id = opt2.get("id", &"") as StringName
	var comp_before: int = crew.get_companion_count()
	var recruit_ok: bool = es.resolve_option(recruit_opt_id, g.build_event_context())
	_check("B10: 同日解锁空位后正式招募成功，记入已迎客且移出当日候船名单",
		recruit_ok and crew.get_companion_count() == comp_before + 1
		and es.is_dockside_recruited_today()
		and not es.get_dockside_candidate_ids(g.build_event_context()).has(first_cid))

	# 存档兼容：SCHEMA_VERSION == 1；旧档缺新字段无损读取；新字段完整还原
	_check("S1: SaveManager.SCHEMA_VERSION 严格维持为 1", SaveManagerScript.SCHEMA_VERSION == 1)
	es.set_duo_dispatch_pity_count(1)
	var saved_state: Dictionary = es.export_state()
	var legacy_state: Dictionary = saved_state.duplicate(true)
	legacy_state.erase("dockside_day")
	legacy_state.erase("dockside_candidate_ids")
	legacy_state.erase("dockside_recruited_today")
	legacy_state.erase("duo_dispatch_pity_count")
	es.import_state(legacy_state)
	_check("S2: 缺失 v0.5 新字段的老格式存档无损读取并按默认值安全初始化",
		es.get_duo_dispatch_pity_count() == 0 and not es.is_dockside_recruited_today())
	es.import_state(saved_state)
	_check("S3: 含新字段的存档读档后准确还原当日候船名单、已迎客标记与保底计数",
		es.get_duo_dispatch_pity_count() == 1
		and es.is_dockside_recruited_today()
		and es.get_dockside_candidate_ids({"day": 3}).size() == cands_before.size() - 1)

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_channel_d_duo_pity_and_tactical_loot() -> void:
	var g: Node = _spawn_sandbox()
	await get_tree().process_frame
	var es: EventSystem = g.get_event_system()
	var crew: CrewSystem = g._crew
	var dispatch: CrewDispatchSystem = g._dispatch
	var econ: ScrapEconomy = g._economy
	var eis: EmergencyItemSystem = g.emergency_items
	var artworks: ArtworkSystem = g._artworks
	var weather: WeatherSystem = g._weather
	var emergency_bar: HudEmergencyBar = g.emergency_bar

	# 解锁席位并招募一名同伴（第一位非船长角色）
	crew.unlock_all_slots()
	var target_comp: StringName = &""
	for card_d2: Dictionary in crew.get_registry().get_all_cards():
		var cid: StringName = StringName(str(card_d2.get("id", "")))
		if cid != &"" and cid != crew.get_captain_id() and crew.can_recruit_companion(cid):
			crew.recruit_companion(cid)
			target_comp = cid
			break
	_check("D0: 招募测试同伴用于双人探查验证（%s）" % String(target_comp), target_comp != &"")

	# 1) 真实混池下 dispatch_duo 不再被 priority=15 淘汰
	var mix_ctx: Dictionary = g.build_event_context()
	mix_ctx["dispatch_pool_ids"] = [EventCardRegistry.POOL_DISPATCH_DUO, EventCardRegistry.POOL_DAY_START]
	mix_ctx["dispatch_preferred_pools"] = [EventCardRegistry.POOL_DISPATCH_DUO]
	var mix_cands: Array[Dictionary] = es.get_dispatch_candidates(target_comp, mix_ctx)
	var duo_in_mix: int = 0
	var solo_in_mix: int = 0
	for c: Dictionary in mix_cands:
		if str(c.get("dispatch_pool", "")) == EventCardRegistry.POOL_DISPATCH_DUO:
			duo_in_mix += 1
		else:
			solo_in_mix += 1
	_check("D1: 真实混池下 dispatch_duo 不被 priority=15 抹杀（duo=%d, solo=%d）" % [duo_in_mix, solo_in_mix],
		duo_in_mix > 0 and solo_in_mix > 0)

	# 2) 方案 B 保底：连续 1 次普通日常探查后（pity=1），下一次合法探查 100% 必出 dispatch_duo 并清零保底
	es.set_duo_dispatch_pity_count(1)
	var forced_cands: Array[Dictionary] = es.get_dispatch_candidates(target_comp, mix_ctx)
	var all_duo: bool = not forced_cands.is_empty()
	for fc: Dictionary in forced_cands:
		if str(fc.get("dispatch_pool", "")) != EventCardRegistry.POOL_DISPATCH_DUO:
			all_duo = false
	_check("D2: 保底就绪（pity=1）时候选池 100%% 锁定为 dispatch_duo（count=%d）" % forced_cands.size(), all_duo)

	# 预报雷暴（含 periodic_power_surge）以检验路线 A 对口道具（铜芯保险丝）
	weather.override_forecast(&"thunderstorm")
	var inv_res: Dictionary = dispatch.try_dispatch(target_comp, CrewDispatchSystem.STATION_INVESTIGATION)
	var opened_card: Dictionary = es.get_active_card()
	var opts: Array = opened_card.get("options", []) as Array
	_check("D3: 保底触发成功打开双人探查卡并清零保底，生成 2 个战术战利品按钮（opts=%d, pity=%d）" % [opts.size(), es.get_duo_dispatch_pity_count()],
		bool(inv_res.get("ok", false)) and bool(inv_res.get("opened_event", false))
		and bool(opened_card.get("is_duo_dispatch", false))
		and es.get_duo_dispatch_pity_count() == 0
		and opts.size() == 2)

	# 验证路线 A：获得对口应急道具 + 废料，且防双结算；无工坊（T1/T2）入夜可直接使用
	var opt_a: Dictionary = opts[0] as Dictionary
	var opt_a_id: StringName = opt_a.get("id", &"") as StringName
	var expected_item_id: String = str((opt_a.get("dispatch_payload", {}) as Dictionary).get("emergency_item_id", ""))
	var scrap_before_a: int = econ.get_scrap()
	var item_before_a: int = eis.get_count(expected_item_id)
	var ok_a1: bool = es.resolve_option(opt_a_id)
	var scrap_after_a1: int = econ.get_scrap()
	var item_after_a1: int = eis.get_count(expected_item_id)
	var ok_a2: bool = es.resolve_option(opt_a_id)
	_check("D4: 选择路线 A 准确发放废料与对口应急道具，且严防二次点击双结算（item=%s）" % expected_item_id,
		ok_a1 and not ok_a2 and expected_item_id != ""
		and item_after_a1 == item_before_a + 1
		and econ.get_scrap() == scrap_after_a1
		and scrap_after_a1 > scrap_before_a)

	# T1/T2 未建工坊验证：道具栏在 NIGHT 可见且可直接消耗使用
	_check("D5: 当前未建蒸汽工坊（has_active_workshop == false）", not eis.has_active_workshop())
	g._cycle.phase = GameCycle.Phase.NIGHT
	emergency_bar.set_phase(GameCycle.Phase.NIGHT)
	await get_tree().process_frame
	var slot_btn: Button = emergency_bar.get_slot_button(expected_item_id)
	var bar_vis_before_use: bool = emergency_bar.visible
	var btn_vis_before_use: bool = slot_btn != null and slot_btn.visible
	# 模拟跳闸以便铜芯保险丝可立即生效消耗
	var sources: Array[Vector2i] = g._flood.get_power_source_cells()
	if not sources.is_empty():
		g._flood.trip_source(sources[0])
	var use_res: Dictionary = eis.use_item(expected_item_id)
	_check("D6: T1/T2 无工坊时应急道具栏入夜可见且成品道具可正常使用消耗",
		bar_vis_before_use and btn_vis_before_use and bool(use_res.get("ok", false))
		and eis.get_count(expected_item_id) == item_before_a)

	# 切回白昼次日，测试路线 B（奉纳玉或名作保底 +1）与空池/失败不误改保底计数
	g._cycle.phase = GameCycle.Phase.DAY
	g._cycle.day_index = 2
	dispatch.begin_day(2)
	es.on_day_started(2)
	es.set_duo_dispatch_pity_count(1)
	# 模拟模态占用导致技术性失败：不应改变 pity
	es.voyage_frozen = true
	var fail_res: Dictionary = es.trigger_dispatch_story(target_comp, mix_ctx)
	es.voyage_frozen = false
	_check("D7: 派遣技术性失败不误改双人保底计数",
		str(fail_res.get("status", "")) == "failed" and es.get_duo_dispatch_pity_count() == 1)

	# 再次触发双人探查并选择路线 B
	var jade_before_b: int = econ.get_spirit_jade()
	var pity_before_b: int = artworks.get_salvage_pity()
	var scrap_before_b: int = econ.get_scrap()
	var inv_res_b: Dictionary = dispatch.try_dispatch(target_comp, CrewDispatchSystem.STATION_INVESTIGATION)
	var opts_b: Array = es.get_active_card().get("options", []) as Array
	var opt_b_id: StringName = (opts_b[1] as Dictionary).get("id", &"") as StringName
	var ok_b1: bool = es.resolve_option(opt_b_id)
	var ok_b2: bool = es.resolve_option(opt_b_id)
	var gained_jade: bool = econ.get_spirit_jade() > jade_before_b
	var gained_art_pity: bool = artworks.get_salvage_pity() == pity_before_b + 1
	_check("D8: 选择路线 B 准确获得奉纳玉或名作打捞保底 +1，且不可重复结算",
		bool(inv_res_b.get("ok", false)) and ok_b1 and not ok_b2
		and econ.get_scrap() > scrap_before_b and (gained_jade or gained_art_pity))

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_v04_event_chips() -> void:
	var g: Node = _spawn_sandbox()
	await get_tree().process_frame
	var es: EventSystem = g.get_event_system()
	var reg: EventCardRegistry = es.get_registry()
	var eis: EmergencyItemSystem = g.emergency_items
	var weather: WeatherSystem = g._weather

	# 注册一张使用全部 v0.4 新条件芯片与 add_emergency_item 效果芯片的内存测试卡
	var test_card: Dictionary = {
		"id": "test_baton27_v04_chips",
		"pool": "salvage",
		"priority": 99,
		"weight": 100,
		"cooldown_days": 0,
		"unique_per_run": false,
		"title": "v0.4 芯片校验卡",
		"body": "测试新条件与效果芯片。",
		"conditions": [
			{"type": "min_hull_tier", "params": {"tier": 2}},
			{"type": "max_hull_tier", "params": {"tier": 3}},
			{"type": "voyage_mode", "params": {"mode": "endless"}},
			{"type": "has_workshop", "params": {"value": false}},
			{"type": "min_emergency_item", "params": {"item_id": "", "min": 1}},
			{"type": "forecast_has_chip", "params": {"chip_type": "cold_deck_slip"}},
		],
		"options": [
			{
				"id": "grant_match",
				"label": "按海况发放应急道具",
				"effects": [
					{"type": "add_emergency_item", "params": {"item_id": "forecast_match", "amount": 1}}
				]
			},
			{
				"id": "grant_unknown",
				"label": "未知 ID 安全测试",
				"effects": [
					{"type": "add_emergency_item", "params": {"item_id": "nonexistent_item_xyz", "amount": 1}}
				]
			}
		]
	}
	_check("C1: EventCardRegistry 白名单成功注册含全部 v0.4 新芯片的测试卡", reg.register_card_for_test(test_card))
	var norm_card: Dictionary = reg.get_card(&"test_baton27_v04_chips")
	var conds: Array = norm_card.get("conditions", []) as Array

	# 复合天气：主卡 thunderstorm + 副卡 cold_snap，检验 forecast_has_chip 能命中副卡的 cold_deck_slip
	weather.set_voyage_context("endless", 9)
	weather.override_forecast_pair(&"thunderstorm", &"cold_snap")

	# 未满足条件（hull_tier=1, 道具 0）
	var ctx_fail: Dictionary = {"day": 1, "hull_tier": 1, "voyage_mode": "endless", "has_workshop": false, "weather": weather, "emergency_items": eis}
	_check("C2: min_hull_tier=2 在 T1 且无道具时正确拦截", not es.evaluate_conditions(conds, ctx_fail))

	# 发放 1 件道具 + hull_tier=2 -> 全部满足（含复合天气副卡芯片）
	var defs: Array[Dictionary] = eis.get_item_definitions()
	var first_item_id: String = str(defs[0].get("id", ""))
	eis.add_item(first_item_id, 1)
	var ctx_pass: Dictionary = {"day": 1, "hull_tier": 2, "voyage_mode": "endless", "has_workshop": false, "weather": weather, "emergency_items": eis}
	_check("C3: T2 + endless + has_workshop=false + min_emergency_item=1 + 复合天气副卡 forecast_has_chip 全部命中",
		es.evaluate_conditions(conds, ctx_pass))

	# 校验 max_hull_tier=3 与 voyage_mode="standard" 边界
	var ctx_std: Dictionary = ctx_pass.duplicate()
	ctx_std["voyage_mode"] = "standard"
	_check("C4: voyage_mode='endless' 在 standard 模式下正确拦截", not es.evaluate_conditions(conds, ctx_std))

	# 校验指定 item_id 的 min_emergency_item
	var specific_cond: Dictionary = {"type": "min_emergency_item", "params": {"item_id": first_item_id, "min": 1}}
	var specific_cond_2: Dictionary = {"type": "min_emergency_item", "params": {"item_id": first_item_id, "min": 2}}
	_check("C5: min_emergency_item 指定 item_id 精确计数校验",
		es.evaluate_condition(specific_cond, ctx_pass) and not es.evaluate_condition(specific_cond_2, ctx_pass))

	# 触发测试卡并执行 add_emergency_item("forecast_match")
	var total_before: int = eis.get_total_count()
	var opened: Dictionary = es.trigger_card(&"test_baton27_v04_chips", ctx_pass)
	var ok_eff: bool = es.resolve_option(&"grant_match", ctx_pass)
	_check("C6: add_emergency_item(forecast_match) 正确按海况发放成品道具",
		not opened.is_empty() and ok_eff and eis.get_total_count() == total_before + 1)

	# 未知 ID 安全警告不崩溃
	es.trigger_card(&"test_baton27_v04_chips", ctx_pass)
	var ok_unk: bool = es.resolve_option(&"grant_unknown", ctx_pass)
	_check("C7: add_emergency_item 未知 ID 安全告警不崩溃且不改库存",
		ok_unk and eis.get_total_count() == total_before + 1)

	_cleanup_sandbox(g)
	await get_tree().process_frame


func _test_redlines() -> void:
	# 1) 10 个核心冻结文件 SHA256 零漂移
	var frozen_ok: bool = true
	for rel: String in FROZEN_SHA.keys():
		var actual: String = _sha256_file("res://" + rel)
		if actual != str(FROZEN_SHA[rel]):
			printerr("FROZEN DRIFT: %s expected=%s actual=%s" % [rel, str(FROZEN_SHA[rel]), actual])
			frozen_ok = false
	_check("R1: 10 个核心冻结文件 SHA256 零漂移", frozen_ok)

	# 2) 4 套字库 SHA256 零漂移
	var font_ok: bool = true
	for rel_f: String in FONT_SHA.keys():
		var actual_f: String = _sha256_file("res://" + rel_f)
		if actual_f != str(FONT_SHA[rel_f]):
			printerr("FONT DRIFT: %s expected=%s actual=%s" % [rel_f, str(FONT_SHA[rel_f]), actual_f])
			font_ok = false
	_check("R2: 4 套子集字体 SHA256 零漂移", font_ok)

	# 3) art_manifest.json 维持 sprites=163, event_illustrations=301
	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	var sp_cnt: int = (manifest.get("sprites", {}) as Dictionary).size()
	var ill_cnt: int = (manifest.get("event_illustrations", {}) as Dictionary).size()
	_check("R3: art_manifest.json 升级为 sprites=247, event_illustrations=658（实际 %d/%d）" % [sp_cnt, ill_cnt],
		sp_cnt == 247 and ill_cnt == 658)

	# 4) data/events/ 维持 218 文件 / 319 卡
	var load_res: Dictionary = CardLoader.load_card_entries("res://data/events")
	var files_cnt: int = (load_res.get("files_loaded", []) as Array).size()
	var cards_cnt: int = (load_res.get("cards", []) as Array).size()
	_check("R4: data/events/ 升级为 302 文件 / 676 卡（实际 %d/%d）" % [files_cnt, cards_cnt],
		files_cnt == 302 and cards_cnt == 676)
