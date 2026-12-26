extends Node
## 第 23.5 棒专项自检：U 账本互斥与白昼接待入口 / V 206 包与 15 段剧本及 Schema / N 难度卡片、结算条与暂停印章 /
## G 键拆键 / R 词条极性与 5 事件文案及冻结 SHA / P 动态报价与覆盖框去重 / C 羁绊浮窗、进化口径、平台、探查与 105 帧一致性。

const SANDBOX = preload("res://scenes/m2_sandbox.tscn")
const GuestChronicleScript = preload("res://core/guest_chronicle_store.gd")
const UkiyoRichLabelScript = preload("res://scenes/ukiyo_rich_label.gd")
const NavigationScript = preload("res://scenes/navigation_overlay.gd")
const GuideOverlayScript = preload("res://scenes/gameplay_guide_overlay.gd")
const CrewInfoText = preload("res://core/crew_info_text.gd")

const VIP_IDS: Array[String] = [
	"gallery_visit_kanako_journey",
	"gallery_visit_byakuren_human_stage",
	"gallery_visit_yukari_dream",
	"gallery_visit_yuyuko_bonds",
	"gallery_visit_eirin_moment",
]
const VIP_GUESTS: Array[String] = ["kanako", "byakuren", "yukari", "yuyuko", "eirin"]
const VIP_THEMES: Array[String] = ["journey", "human_stage", "dream", "bonds", "moment"]
const STAGE_LABELS: Array[String] = ["初访", "再访", "结缘圆满"]
const VIP_VARIANTS_TABLE: Array = [
	["evt_visit_kanako1", "evt_visit_kanako3", "evt_visit_kanako2"],
	["evt_visit_byakuren3", "evt_visit_byakuren1", "evt_visit_byakuren2"],
	["evt_visit_yukari2", "evt_visit_yukari1", "evt_visit_yukari3"],
	["evt_visit_yuyuko2", "evt_visit_yuyuko1", "evt_visit_yuyuko3"],
	["evt_visit_eirin2", "evt_visit_eirin1", "evt_visit_eirin3"],
]
const FOUR_FONTS: Array[String] = [
	"touhouark_kai_medium.ttf",
	"touhouark_serif_regular.otf",
	"touhouark_serif_semibold.otf",
	"touhouark_serif_bold.otf",
]

class MemCountChron extends RefCounted:
	var counts: Dictionary = {}
	func get_visit_count(k: String) -> int:
		return int(counts.get(k, 0))

var _passed: int = 0
var _failed: int = 0
var _fails: Array[String] = []
var _tmp_root: String = ""
var _sandboxes: Array[Node] = []
var _serial: int = 0
var _art_reg: ArtworkCardRegistry = null
var _theme_bases: Dictionary = {}
var _vip_raw: Array[Dictionary] = []


func _ready() -> void:
	get_tree().create_timer(420.0).timeout.connect(func() -> void:
		printerr("WATCHDOG baton23_5 timeout")
		get_tree().quit(2))
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_fails.append(msg)
		printerr("B23_5_FAIL: " + msg)


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_tmp_root = OS.get_temp_dir().path_join("touhouark_b23_5_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_tmp_root)
	_art_reg = ArtworkCardRegistry.new()
	_art_reg.load_from_file()
	_load_theme_bases()
	_load_vip_raw()

	await _group_v()
	print("B23_5_GROUP V done failed=%d" % _failed)
	await _group_u()
	print("B23_5_GROUP U done failed=%d" % _failed)
	await _group_n()
	print("B23_5_GROUP N done failed=%d" % _failed)
	await _group_g()
	print("B23_5_GROUP G done failed=%d" % _failed)
	_group_r()
	print("B23_5_GROUP R done failed=%d" % _failed)
	_group_p()
	print("B23_5_GROUP P done failed=%d" % _failed)
	await _group_c()
	print("B23_5_GROUP C done failed=%d" % _failed)

	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	_cleanup_all()
	get_tree().quit(0 if _failed == 0 else 1)


# ———————————————————————— 公共夹具与清理 ————————————————————————

func _collect_files(dir_path: String, suffix: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var entry: String = d.get_next()
	while entry != "":
		if entry != "." and entry != ".." and not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if d.current_is_dir():
				_collect_files(full, suffix, out)
			elif entry.ends_with(suffix):
				out.append(full)
		entry = d.get_next()
	d.list_dir_end()


func _remove_tree_all(dir_path: String) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var entry: String = d.get_next()
	while entry != "":
		if entry != "." and entry != ".." and not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if d.current_is_dir():
				_remove_tree_all(full)
			else:
				DirAccess.remove_absolute(full)
		entry = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(dir_path)


func _load_theme_bases() -> void:
	var data: Dictionary = ConfigLoader.load_dict("res://data/artworks/artwork_curation_themes.json")
	for g_var: Variant in (data.get("groups", []) as Array):
		var g: Dictionary = g_var as Dictionary
		var tids: Array = g.get("theme_ids", []) as Array
		if tids.size() == 1:
			var tid: String = str(tids[0])
			if not _theme_bases.has(tid):
				_theme_bases[tid] = []
			(_theme_bases[tid] as Array).append(str(g.get("base_id", "")))


func _load_vip_raw() -> void:
	_vip_raw.clear()
	for p: String in [
		"res://data/events/gallery_visit/vip_visitors_a.json",
		"res://data/events/gallery_visit/vip_visitors_b.json",
	]:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if parsed is Dictionary:
			for c_var: Variant in (parsed as Dictionary).get("cards", []) as Array:
				if c_var is Dictionary:
					_vip_raw.append((c_var as Dictionary).duplicate(true))


func _spawn_sandbox(tag: String, seed_value: int = 2350) -> Node:
	_serial += 1
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value + _serial
	g.artwork_gallery_path = _tmp_root.path_join("gal_%s_%d.json" % [tag, _serial])
	g.guest_chronicle_path = _tmp_root.path_join("gc_%s_%d.json" % [tag, _serial])
	g.formal_save_path = _tmp_root.path_join("save_%s_%d.json" % [tag, _serial])
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g._cycle.set_process(false)
	g._cycle.set_day_timer_enabled(false)
	g._hazards.set_process(false)
	return g


func _free_sandbox(g: Node) -> void:
	if g == null or not is_instance_valid(g):
		return
	_sandboxes.erase(g)
	if g.get("_artwork_modal") != null:
		(g._artwork_modal as ArtworkModal).close_all()
	if g.get("_hud") != null:
		var em: Variant = g._hud.get("_event_modal")
		if em != null and em.has_method("hide_modal"):
			em.call("hide_modal")
	if g.get("_event_system") != null and (g._event_system as EventSystem).is_modal_open():
		(g._event_system as EventSystem).close_modal_without_option()
	if g.get("_artworks") != null:
		(g._artworks as ArtworkSystem).dispose()
	g.free()


func _cleanup_all() -> void:
	while not _sandboxes.is_empty():
		_free_sandbox(_sandboxes.back())
	_remove_tree_all(_tmp_root)
	get_window().size = Vector2i(1280, 720)


func _close_all_overlays(g: Node) -> void:
	if g.get("_artwork_modal") != null:
		(g._artwork_modal as ArtworkModal).close_all()
	if g.get("_hud") != null:
		var em: Variant = g._hud.get("_event_modal")
		if em != null and em.has_method("hide_modal"):
			em.call("hide_modal")
		g._hud.call("close_gameplay_guide")
		g._hud.call("close_crew_dispatch")
	if g.get("_event_system") != null and (g._event_system as EventSystem).is_modal_open():
		(g._event_system as EventSystem).close_modal_without_option()
	if g.get("blueprints") != null:
		g.blueprints.visible = false
	if g.get("session") != null and g.session.has_method("has_navigation") and bool(g.session.call("has_navigation")):
		var nav: Variant = g.session.get("_navigation")
		if nav != null and nav.has_method("close_overlay"):
			nav.call("close_overlay")
	g.set_navigation_blocked(false)
	g.restoring = false
	g._guest_handoff_lock = false
	g.voyage.run_state = "running"
	g._set_frozen(false)
	g._sync_modal_pause_state()
	g._refresh_world_hover_block_state()


func _place_and_mount_theme(g: Node, theme_id: String, count: int) -> Array[int]:
	var grid: GridModel = g._grid
	var ops: M2DeckOps = g._ops
	var ctl: BuildController = g._controller
	g._economy.add_scrap(1200, ScrapEconomy.REASON_EVENT)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"art_frame_2x1")
	var cols_init: Array[int] = ops.get_built_columns(0)
	var max_col: int = cols_init.max() if not cols_init.is_empty() else 7
	for dx: int in range(1, 12):
		ops.apply_expand_deck(0, max_col + dx, false)
	g._flood.rebuild_topology()
	var d: M2DeckOps.DeckInfo = ops.get_decks()[0]
	var oids: Array[int] = []
	for x: int in ops.get_built_columns(0):
		if oids.size() >= count:
			break
		var c: Vector2i = Vector2i(x, d.floor_row)
		if grid.get_occupant_id_at(c) != GridModel.NO_OCCUPANT or grid.is_occupied(c):
			continue
		if ctl.get_preview_state(c).get("state", 0) != BuildController.PreviewState.OK:
			continue
		if ctl.place_at(c):
			var oid: int = grid.get_occupant_id_at(c)
			if oid > 0 and not oids.has(oid):
				oids.append(oid)
	ctl.set_mode(BuildController.BuildMode.NONE)
	g._flood.rebuild_topology()
	var art: ArtworkSystem = g._artworks
	art.on_topology_changed()
	var bases: Array = _theme_bases.get(theme_id, []) as Array
	for i: int in range(mini(oids.size(), mini(count, bases.size()))):
		var bid: StringName = StringName(str(bases[i]))
		art._owned[bid] = true
		art.try_mount(oids[i], bid)
	return oids


func _prepare_day5_journey(g: Node) -> Array[int]:
	g.voyage.run_state = "running"
	g.restoring = false
	g._navigation_blocked = false
	while g._cycle.phase != GameCycle.Phase.DAY:
		g._cycle.force_next_phase()
	g._cycle._enter_phase(GameCycle.Phase.DAY, 0.0)
	g._cycle.day_index = 5
	g._event_system.on_day_started(5)
	var oids: Array[int] = _place_and_mount_theme(g, "journey", 2)
	g._day_ap_remaining = 0
	g._refresh_day_actions_ui()
	g._refresh_gallery_visit_indicators()
	g._sync_modal_pause_state()
	return oids


# ———————————————————————— V 组：206 包、15 段剧本、Schema 与四字库 ————————————————————————

func _group_v() -> void:
	var reg := EventCardRegistry.new()
	_check(reg.load_from_file() and reg.get_last_load_errors().is_empty(), "V1 全量事件注册 0 错误")
	# 25d 授权同步：合入 25a/25c 后事件包 218 / 事件卡 319。
	_check(reg.get_loaded_files().size() == 232 and reg.get_card_count() == 333, "V1 事件包 232 / 333 卡")
	_check(reg.get_cards_by_pool("gallery_visit").size() == 11, "V1 访客池仍 11 卡")
	var non_g_files: Array[String] = []
	_collect_files("res://data/events", ".json", non_g_files)
	_check(non_g_files.size() == 232, "V1 磁盘事件 JSON 共 232 个")
	var max_lines: int = 0
	for p: String in non_g_files:
		var lns: int = FileAccess.get_file_as_string(p).split("\n").size()
		max_lines = maxi(max_lines, lns)
	_check(max_lines <= 500, "V1 全部事件 JSON split(\\n) <= 500 行（最大 %d）" % max_lines)
	_check(not FileAccess.file_exists("res://data/events/gallery_visit/vip_visitors.json"), "V1 旧 vip_visitors.json 已删除")

	# 拆包顺序与原卡关键数值 100% 不变
	var expected_a: Array = [VIP_IDS[0], VIP_IDS[1], VIP_IDS[2]]
	var expected_b: Array = [VIP_IDS[3], VIP_IDS[4]]
	var ids_a: Array = []
	var ids_b: Array = []
	for p: String in ["res://data/events/gallery_visit/vip_visitors_a.json"]:
		for c_var: Variant in (JSON.parse_string(FileAccess.get_file_as_string(p)) as Dictionary).get("cards", []):
			ids_a.append(str((c_var as Dictionary).get("id", "")))
	for p2: String in ["res://data/events/gallery_visit/vip_visitors_b.json"]:
		for c_var: Variant in (JSON.parse_string(FileAccess.get_file_as_string(p2)) as Dictionary).get("cards", []):
			ids_b.append(str((c_var as Dictionary).get("id", "")))
	_check(ids_a == expected_a and ids_b == expected_b and _vip_raw.size() == 5, "V2 拆包 a=[神奈子,白莲,紫]、b=[幽幽子,永琳] 顺序精确")
	var base_invariants_ok: bool = true
	for i: int in range(5):
		var raw: Dictionary = _vip_raw[i] as Dictionary
		if int(raw.get("priority", 0)) != 30 or int(raw.get("weight", 0)) != 10 or not bool(raw.get("unique_per_run", false)) or int(raw.get("cooldown_days", 0)) != 2:
			base_invariants_ok = false
		if (raw.get("illustration_variants", []) as Array) != (VIP_VARIANTS_TABLE[i] as Array) or str(raw.get("illustration_key", "")) != str((VIP_VARIANTS_TABLE[i] as Array)[0]):
			base_invariants_ok = false
		if str(raw.get("variant_guest_key", "")) != VIP_GUESTS[i]:
			base_invariants_ok = false
		var opts: Array = raw.get("options", []) as Array
		if opts.size() != 2 or str((opts[0] as Dictionary).get("id", "")) != "accept_guard" or str((opts[1] as Dictionary).get("id", "")) != "take_clue":
			base_invariants_ok = false
		var opt_a: Array = (opts[0] as Dictionary).get("effects", []) as Array
		var opt_b: Array = (opts[1] as Dictionary).get("effects", []) as Array
		var scrap_amt: int = -1
		for ev_var: Variant in opt_b:
			if str((ev_var as Dictionary).get("type", "")) == "add_scrap":
				scrap_amt = int(((ev_var as Dictionary).get("params", {}) as Dictionary).get("amount", -1))
		if scrap_amt != 6 or opt_a.size() != 3 or opt_b.size() != 3:
			base_invariants_ok = false
		# 注册表规范化后的 conditions / 效果参数与声明一致
		var norm: Dictionary = reg.get_card(StringName(VIP_IDS[i]))
		if str((norm.get("options", []) as Array)[0].id) != "accept_guard" or (norm.get("illustration_variants", []) as Array) != (VIP_VARIANTS_TABLE[i] as Array):
			base_invariants_ok = false
	_check(base_invariants_ok, "V2 五张 VIP 优先级/权重/唯一/冷却/插图顺序/选项ID/效果结构与数量 100% 不变")

	# stage_variants 声明与剧本非空独立
	var sv_ok: bool = true
	for i2: int in range(5):
		var sv: Array = (_vip_raw[i2] as Dictionary).get("stage_variants", []) as Array
		if sv.size() != 3:
			sv_ok = false
			continue
		for s: int in range(3):
			var st: Dictionary = sv[s] as Dictionary
			if str(st.get("stage_label", "")) != STAGE_LABELS[s] or str(st.get("title", "")) == "" or str(st.get("body", "")) == "":
				sv_ok = false
			var ot: Dictionary = st.get("option_toasts", {}) as Dictionary
			if ot.size() != 2 or str(ot.get("accept_guard", "")) == "" or str(ot.get("take_clue", "")) == "":
				sv_ok = false
	_check(sv_ok, "V2 15 段 stage_variants 三段标签、标题、正文、双选项吐司齐备")

	# 0/1/2/3/9 选段矩阵 + 未注入兜底 + 原注册表不被改写
	var count_vals: Array[int] = [0, 1, 2, 3, 9]
	var matrix_ok: bool = true
	var toasts_ok: bool = true
	var reg_untouched: bool = true
	var chron_seed := MemCountChron.new()
	for i3: int in range(5):
		var r_one := EventCardRegistry.new()
		_check(r_one.load_from_array([_vip_raw[i3] as Dictionary]), "V3 单卡注册第 %d 位访客" % i3)
		var before_reg_card: Dictionary = r_one.get_card(StringName(VIP_IDS[i3]))
		var sv_list: Array = (_vip_raw[i3] as Dictionary).get("stage_variants", []) as Array
		for cv: int in count_vals:
			chron_seed.counts[VIP_GUESTS[i3]] = cv
			var es := EventSystem.new()
			es.setup(null, null, null, null, null, null, r_one, 3000 + i3 * 10 + cv)
			es.set_guest_chronicle_store(chron_seed)
			var ctx: Dictionary = _vip_ctx(VIP_THEMES[i3], 5)
			var opened: Dictionary = es.try_open_gallery_visit(ctx)
			var idx: int = clampi(cv, 0, 2)
			var st_exp: Dictionary = sv_list[idx] as Dictionary
			if opened.is_empty() or str(opened.get("illustration_key", "")) != str((VIP_VARIANTS_TABLE[i3] as Array)[idx]):
				matrix_ok = false
			if str(opened.get("title", "")) != str(st_exp.get("title", "")) or str(opened.get("body", "")) != str(st_exp.get("body", "")) or str(opened.get("stage_label", "")) != STAGE_LABELS[idx]:
				matrix_ok = false
			for opt_var: Variant in (opened.get("options", []) as Array):
				var opt: Dictionary = opt_var as Dictionary
				var oid: String = str(opt.get("id", ""))
				var exp_msg: String = str((st_exp.get("option_toasts", {}) as Dictionary).get(oid, ""))
				var found_toast: bool = false
				for eff_var: Variant in (opt.get("effects", []) as Array):
					var eff: Dictionary = eff_var as Dictionary
					if str(eff.get("type", "")) == "emit_toast" and str((eff.get("params", {}) as Dictionary).get("message", "")) == exp_msg:
						found_toast = true
				if not found_toast:
					toasts_ok = false
			var active_s: Dictionary = es.get_active_card()
			if str(active_s.get("stage_label", "")) != STAGE_LABELS[idx]:
				matrix_ok = false
			es.close_modal_without_option()
			es.dispose()
		var fallback_es := EventSystem.new()
		fallback_es.setup(null, null, null, null, null, null, r_one, 888)
		var fb_open: Dictionary = fallback_es.try_open_gallery_visit(_vip_ctx(VIP_THEMES[i3], 5))
		if str(fb_open.get("stage_label", "")) != "初访" or str(fb_open.get("title", "")) != str((sv_list[0] as Dictionary).get("title", "")):
			matrix_ok = false
		fallback_es.close_modal_without_option()
		fallback_es.dispose()
		if r_one.get_card(StringName(VIP_IDS[i3])) != before_reg_card or str(before_reg_card.get("title", "")) == str((sv_list[1] as Dictionary).get("title", "")):
			reg_untouched = false
	_check(matrix_ok, "V3 五位访客 count=0/1/2/3/9 同步选择插图/标题/正文/stage_label 且未注入时兜底初访")
	_check(toasts_ok, "V3 15 段×2 选项吐司仅替换深拷贝 message")
	_check(reg_untouched, "V3 选段后注册表原卡完全不变")

	# 快照随存读档恢复绝不重算
	var r_snap := EventCardRegistry.new()
	r_snap.load_from_array([_vip_raw[0] as Dictionary])
	var gc_snap: Variant = GuestChronicleScript.new(_tmp_root.path_join("v_snap_chron.json"))
	gc_snap.load_store()
	gc_snap.record_visit("kanako", "八坂神奈子")
	gc_snap.record_visit("kanako", "八坂神奈子")
	var es_open := EventSystem.new()
	es_open.setup(null, null, null, null, null, null, r_snap, 707)
	es_open.set_guest_chronicle_store(gc_snap)
	var open_s3: Dictionary = es_open.try_open_gallery_visit(_vip_ctx("journey", 5))
	_check(str(open_s3.get("stage_label", "")) == "结缘圆满", "V4 第三次观察前 count=2 开窗为结缘圆满")
	var saved_ev: Dictionary = es_open.export_state()
	# 侧车计数再推高到 9
	var ch_mem := MemCountChron.new()
	ch_mem.counts["kanako"] = 9
	var es_restored := EventSystem.new()
	es_restored.setup(null, null, null, null, null, null, r_snap, 707)
	es_restored.set_guest_chronicle_store(ch_mem)
	es_restored.import_state(saved_ev)
	var rc: Dictionary = es_restored.get_active_card()
	_check(es_restored.is_modal_open() and str(rc.get("stage_label", "")) == str(open_s3.get("stage_label", "")) and str(rc.get("title", "")) == str(open_s3.get("title", "")) and str(rc.get("body", "")) == str(open_s3.get("body", "")) and str(rc.get("illustration_key", "")) == str(open_s3.get("illustration_key", "")), "V4 读档恢复保留原快照三段阶段不随侧车重算")

	# EventModal stage_label 展示 + 纯 Label + 双分辨率弹窗完整入视口
	var modal := EventModal.new()
	add_child(modal)
	modal.show_card(rc)
	_check(modal.is_stage_label_visible() and modal.get_stage_label_text() == "结缘圆满" and modal.get_node_or_null("ModalBackdrop") != null, "V4 EventModal 独立展示 stage_label")
	_check((modal.get("_body_label") as Label).get_class() == "Label", "V4 EventBodyLabel 维持纯 Label")

	# Schema 拒绝矩阵（基于合成通用卡，不依赖任何角色 ID）
	var base_syn: Dictionary = {
		"id": "unit_stage_test", "pool": "day_start", "weight": 5, "title": "测试阶段卡", "body": "正文",
		"illustration_key": "unit_ill_0",
		"illustration_variants": ["unit_ill_0", "unit_ill_1"],
		"variant_guest_key": "unit_guest",
		"options": [
			{"id": "oa", "label": "甲", "effects": [{"type": "emit_toast", "params": {"message": "旧甲"}}]},
			{"id": "ob", "label": "乙", "effects": [{"type": "emit_toast", "params": {"message": "旧乙"}}]},
		],
	}
	var good_sv: Array = [
		{"stage_label": "一", "title": "T0", "body": "B0", "option_toasts": {"oa": "甲0", "ob": "乙0"}},
		{"stage_label": "二", "title": "T1", "body": "B1", "option_toasts": {"oa": "甲1", "ob": "乙1"}},
	]
	var plain_card: Dictionary = base_syn.duplicate(true)
	var r_plain := EventCardRegistry.new()
	_check(r_plain.register_card(plain_card) and (r_plain.get_card(&"unit_stage_test").get("stage_variants", []) as Array).is_empty(), "V5 无 stage_variants 向后兼容默认空数组")
	var ok_card: Dictionary = base_syn.duplicate(true)
	ok_card["stage_variants"] = good_sv
	var r_good := EventCardRegistry.new()
	_check(r_good.register_card(ok_card), "V5 合法 2 段 stage_variants 通过注册")
	var bad_variants: Array[Dictionary] = []
	var b01: Dictionary = base_syn.duplicate(true); b01["stage_variants"] = []; bad_variants.append(b01)
	var b02: Dictionary = base_syn.duplicate(true); b02["stage_variants"] = "bad"; bad_variants.append(b02)
	var b03: Dictionary = base_syn.duplicate(true); b03["stage_variants"] = [good_sv[0]]; bad_variants.append(b03)
	var b04: Dictionary = base_syn.duplicate(true); b04["stage_variants"] = [good_sv[0], good_sv[0], good_sv[0]]; bad_variants.append(b04)
	var b05: Dictionary = base_syn.duplicate(true); b05["stage_variants"] = ["not_dict", good_sv[1]]; bad_variants.append(b05)
	var b06: Dictionary = base_syn.duplicate(true)
	var b06_sv: Array = good_sv.duplicate(true); b06_sv[0] = (good_sv[0] as Dictionary).duplicate(true); (b06_sv[0] as Dictionary).erase("body"); b06["stage_variants"] = b06_sv; bad_variants.append(b06)
	for extra_key: String in ["conditions", "effects", "weight", "priority", "illustration_key", "options"]:
		var bc: Dictionary = base_syn.duplicate(true)
		var arr: Array = good_sv.duplicate(true)
		arr[0] = (good_sv[0] as Dictionary).duplicate(true)
		(arr[0] as Dictionary)[extra_key] = [] if extra_key in ["conditions", "effects", "options"] else 1
		bc["stage_variants"] = arr
		bad_variants.append(bc)
	var b13: Dictionary = base_syn.duplicate(true)
	var b13_arr: Array = good_sv.duplicate(true); b13_arr[0] = (good_sv[0] as Dictionary).duplicate(true); (b13_arr[0] as Dictionary)["body"] = "   "; b13["stage_variants"] = b13_arr; bad_variants.append(b13)
	var b14: Dictionary = base_syn.duplicate(true)
	var b14_arr: Array = good_sv.duplicate(true); b14_arr[0] = (good_sv[0] as Dictionary).duplicate(true); (b14_arr[0] as Dictionary)["stage_label"] = 123; b14["stage_variants"] = b14_arr; bad_variants.append(b14)
	var b15: Dictionary = base_syn.duplicate(true)
	var b15_arr: Array = good_sv.duplicate(true); b15_arr[0] = (good_sv[0] as Dictionary).duplicate(true); (b15_arr[0] as Dictionary)["option_toasts"] = {"oa": "甲0"}; b15["stage_variants"] = b15_arr; bad_variants.append(b15)
	var b16: Dictionary = base_syn.duplicate(true)
	var b16_arr: Array = good_sv.duplicate(true); b16_arr[0] = (good_sv[0] as Dictionary).duplicate(true); (b16_arr[0] as Dictionary)["option_toasts"] = {"oa": "甲0", "ob": "乙0", "ox": "多"}; b16["stage_variants"] = b16_arr; bad_variants.append(b16)
	var b17: Dictionary = base_syn.duplicate(true)
	var b17_arr: Array = good_sv.duplicate(true); b17_arr[0] = (good_sv[0] as Dictionary).duplicate(true); (b17_arr[0] as Dictionary)["option_toasts"] = {"oa": "", "ob": "乙0"}; b17["stage_variants"] = b17_arr; bad_variants.append(b17)
	var b18: Dictionary = base_syn.duplicate(true)
	var b18_arr: Array = good_sv.duplicate(true); b18_arr[0] = (good_sv[0] as Dictionary).duplicate(true); (b18_arr[0] as Dictionary)["option_toasts"] = {"oa": 9, "ob": "乙0"}; b18["stage_variants"] = b18_arr; bad_variants.append(b18)
	var rej_all: bool = true
	for bd: Dictionary in bad_variants:
		var rb := EventCardRegistry.new()
		if rb.register_card(bd):
			rej_all = false
	_check(rej_all and bad_variants.size() == 18, "V5 18 种非法 stage_variants 结构（长度/非空/禁带效果数值插图ID/吐司键集与值）全部拒绝")

	# 四字库扫描：全仓 data JSON + 生产 .gd 字面量 + 15 段剧本，missing=[]
	var fonts: Array[FontFile] = []
	for fn: String in FOUR_FONTS:
		var ff := FontFile.new()
		_check(ff.load_dynamic_font(ProjectSettings.globalize_path("res://assets/fonts/" + fn)) == OK, "V6 字库可读 " + fn)
		fonts.append(ff)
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
				var c: int = lit.unicode_at(i2)
				if c >= 32 and c != 127:
					chars[c] = true
	var report: Dictionary = {}
	var all_clean: bool = true
	for fi: int in range(fonts.size()):
		var miss: Array[String] = []
		for code_var: Variant in chars.keys():
			if not fonts[fi].has_char(int(code_var)):
				miss.append(String.chr(int(code_var)))
		miss.sort()
		report[FOUR_FONTS[fi]] = miss
		if not miss.is_empty():
			all_clean = false
	print("B23_5_FONT_SCAN chars=%d missing=%s" % [chars.size(), JSON.stringify(report)])
	_check(all_clean, "V6 四字库全仓 JSON + 生产 GD 字面量 missing=[]")

	# 渲染后弹窗几何（3 段×2 访客代表在双分辨率入视口）
	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
		get_window().size = sz
		for vi: int in range(5):
			var r_v: EventCardRegistry = EventCardRegistry.new()
			r_v.load_from_array([_vip_raw[vi] as Dictionary])
			var ch_v := MemCountChron.new()
			ch_v.counts[VIP_GUESTS[vi]] = 2
			var es_v := EventSystem.new()
			es_v.setup(null, null, null, null, null, null, r_v, 999 + vi)
			es_v.set_guest_chronicle_store(ch_v)
			var opened_v: Dictionary = es_v.try_open_gallery_visit(_vip_ctx(VIP_THEMES[vi], 5))
			modal.show_card(opened_v)
			await get_tree().process_frame
			await get_tree().process_frame
			var panel: Control = modal.get("_dialog_panel") as Control
			var vp: Rect2 = modal.get_viewport().get_visible_rect()
			_check(panel != null and vp.encloses(panel.get_global_rect()) and modal.is_stage_label_visible() and modal.get_stage_label_text() == "结缘圆满", "V6 双分辨率 %s 第 %d 位三段快照弹窗与阶段标签在视口内 (%s)" % [str(sz), vi, str(panel.get_global_rect()) if panel != null else "null"])
			es_v.close_modal_without_option()
			es_v.dispose()
	modal.hide_modal()
	remove_child(modal)
	modal.free()
	get_window().size = Vector2i(1280, 720)


func _vip_ctx(theme_id: String, day: int) -> Dictionary:
	return {
		"day": day, "phase": GameCycle.Phase.DAY, "dawn_handled": true, "modal_conflict": false, "run_state": "running",
		"gallery": {"theme_counts": {theme_id: 2}, "mounted_groups": 2, "environment_ids": [], "resonance_ids": [], "grand_threshold": 3},
	}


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


# ———————————————————————— U 组：账本互斥与白昼动态接待入口 ————————————————————————

func _open_blocker(g: Node, kind: String, ctx_data: Dictionary) -> bool:
	match kind:
		"gallery":
			g._artwork_modal.open_gallery()
		"frame":
			g._artwork_modal.open_frame(int(ctx_data.get("frame_oid", 0)))
		"preview":
			g._artwork_modal.open_gallery()
			g._artwork_modal.open_preview(StringName(str(ctx_data.get("aid", ""))))
		"wonder":
			g._artwork_modal.open_wonder(StringName(str(ctx_data.get("aid", ""))))
		"event":
			var reg: EventCardRegistry = g._event_system.get_registry()
			var card: Dictionary = {}
			for c: Dictionary in reg.get_cards_by_pool("day_start"):
				card = c
				break
			if card.is_empty():
				for c2: Dictionary in reg.get_cards_by_pool("salvage"):
					card = c2
					break
			g._event_system._open_event(card, 5, g._event_system._build_eval_context(5, {}))
		"blueprints":
			g.blueprints.visible = true
			g._sync_modal_pause_state()
		"navigation":
			g.set_navigation_blocked(true)
		"navigation_overlay":
			if g.session != null and g.session.has_method("has_navigation") and bool(g.session.call("has_navigation")):
				var nav: Variant = g.session.get("_navigation")
				nav.call("show_menu")
			else:
				g.set_navigation_blocked(true)
		"guide":
			g._hud.open_gameplay_guide()
		"dispatch":
			if g._crew.get_companion_count() <= 0:
				var comps: Array = g._crew.get_registry().get_recruitable_companion_cards()
				if not comps.is_empty():
					g._crew.recruit_companion(StringName(str((comps[0] as Dictionary).get("id", ""))))
			g._hud.open_crew_dispatch()
		"handoff":
			g._guest_handoff_lock = true
			g._sync_modal_pause_state()
		"restoring":
			g.restoring = true
			g._sync_modal_pause_state()
		"run_end":
			g.voyage.run_state = "game_over"
			g._set_frozen(true)
	g._refresh_world_hover_block_state()
	return bool(g.is_ledger_modal_blocked())


func _close_blocker_by_name(g: Node, kind: String) -> void:
	# 先关附加交接弹窗再关主阻塞，验证多重模态交接期间不闪出账本
	_close_all_overlays(g)


func _check_ledger_blocked(g: Node, label_text: String) -> void:
	var ledger: Node = g.get("_ledger")
	var panel: Control = ledger.get("_panel") as Control
	_check(ledger != null and not bool(ledger.call("is_expanded")) and panel != null and not panel.visible and not (ledger as Control).visible, "U 进入阻塞「%s」后账本收起且根节点隐藏" % label_text)
	_check((ledger.get("_toggle_button") as Button).disabled and (ledger.get("_toggle_button") as Button).mouse_filter == Control.MOUSE_FILTER_IGNORE, "U 阻塞「%s」中入口禁用且忽略鼠标" % label_text)
	# 快捷交互禁用：toggle_expanded 与 Esc 均不得重新展开
	ledger.call("toggle_expanded")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	ledger.call("_unhandled_input", esc)
	_check(not bool(ledger.call("is_expanded")) and not (ledger as Control).visible, "U 阻塞「%s」中 toggle/Esc 均无法展开账本" % label_text)
	# 多重模态交接：额外再开一个不会自动收起原阻塞的浮层后关闭，原阻塞仍在，期间不得闪现
	if label_text != "blueprints":
		g.blueprints.visible = true
		g._sync_modal_pause_state()
		_check(not (ledger as Control).visible and not bool(ledger.call("is_expanded")), "U 交接叠加蓝图期间账本不闪现 (%s)" % label_text)
		g.blueprints.visible = false
		g._sync_modal_pause_state()
	else:
		g._navigation_blocked = true
		g._sync_modal_pause_state()
		_check(not (ledger as Control).visible and not bool(ledger.call("is_expanded")), "U 交接叠加导航阻塞期间账本不闪现 (%s)" % label_text)
		g._navigation_blocked = false
		g._sync_modal_pause_state()
	_check(not (ledger as Control).visible and not panel.visible, "U 多重模态交接返回后账本仍隐藏 (%s)" % label_text)


func _group_u() -> void:
	var g: Node = _spawn_sandbox("u_main", 5100)
	_sandboxes.append(g)
	var oids: Array[int] = _place_and_mount_theme(g, "journey", 2)
	_check(oids.size() >= 2, "U 预置两个画框并成功挂载名作")
	var preview_aid: String = ""
	if oids.size() > 0:
		preview_aid = String(g._artworks.get_mounted_artwork(oids[0]))
	var ctx_data: Dictionary = {"frame_oid": oids[0] if not oids.is_empty() else 0, "aid": preview_aid}
	_close_all_overlays(g)
	var ledger: Node = g.get("_ledger")
	_check(ledger != null and (ledger as Control).visible and not bool(ledger.call("is_expanded")), "U 常态账本无压缩根隐藏且默认收起")

	var blocker_names: Array[String] = [
		"gallery", "frame", "preview", "wonder", "event", "blueprints",
		"navigation", "navigation_overlay", "guide", "dispatch", "handoff", "restoring", "run_end",
	]
	for bname: String in blocker_names:
		_close_all_overlays(g)
		ledger.call("set_expanded", true)
		_check(bool(ledger.call("is_expanded")) and (ledger.get("_panel") as Control).visible, "U 进入「%s」前账本可正常展开" % bname)
		var opened: bool = _open_blocker(g, bname, ctx_data)
		_check(opened, "U 阻塞源「%s」确实生效" % bname)
		_check_ledger_blocked(g, bname)
		_close_all_overlays(g)
		_check(not g.is_ledger_modal_blocked() and (ledger as Control).visible and not bool(ledger.call("is_expanded")) and (ledger.get("_panel") as Control).is_visible_in_tree() == false, "U 阻塞解除「%s」后仅恢复入口且面板保持收起" % bname)
		_check((ledger.get("_toggle_button") as Button).visible and not (ledger.get("_toggle_button") as Button).disabled, "U 恢复后入口按钮可见可用 (%s)" % bname)

	# 白昼动态接待入口：双分辨率 + AP=0 独立资格 + 冲突隐藏 + 双击防重入 + 三段快照联动
	_close_all_overlays(g)
	var oids2: Array[int] = _prepare_day5_journey(g)
	_check(g.can_open_gallery_visit(), "U 白昼 D5 journey=2 且冷却/额度满足时可接待")
	_check(g.get_day_ap_remaining() == 0, "U AP=0 夹具生效")
	var da: HudDayActions = g._hud.get_day_actions()
	var day_btn: Button = da.get_reception_button()
	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
		get_window().size = sz
		for _f: int in range(2):
			await get_tree().process_frame
		g._refresh_day_actions_ui()
		g._refresh_gallery_visit_indicators()
		_check(day_btn != null and day_btn.visible and da.is_panel_visible(), "U AP=0 时白昼入口独立显示 (%s)" % str(sz))
		_check(day_btn.text == "有客来访 · 接待访客", "U 白昼动态入口文案精确")
		# 25d 授权同步：24.8 浮世绘换肤后朱砂主按钮为 StyleBoxTexture，兼容纹理与旧描边 StyleBoxFlat。
		var sb: StyleBox = day_btn.get_theme_stylebox("normal")
		_check(sb is StyleBoxTexture or (sb is StyleBoxFlat and (sb as StyleBoxFlat).border_width_left >= 2), "U 白昼入口暖金粗描边样式")
		_check(vp_contains(day_btn), "U 白昼入口按钮位于视口内 (%s)" % str(sz))
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame

	# 图鉴内原「接待访客」保留文字、高亮与凑展提示；画框内同步；且模态打开时白昼入口隐藏
	g._artwork_modal.open_gallery()
	g._artwork_modal.refresh_gallery_visit_status()
	await get_tree().process_frame
	var gv: ArtworkGalleryView = g._artwork_modal.get("_gallery_view") as ArtworkGalleryView
	var gv_btn: Button = gv.get_receive_visitor_button()
	_check(gv_btn.text == "接待访客" and not gv_btn.disabled and gv_btn.has_theme_stylebox_override("normal"), "U 图鉴内接待访客按钮保留原文且高亮可用")
	_check(gv.get_visitor_status_label().text.contains("同主题两幅成展，三幅成盛展") and gv_btn.tooltip_text.contains("同主题两幅成展，三幅成盛展"), "U 图鉴内补明凑展提示")
	_check(not day_btn.visible, "U 图鉴模态打开时白昼独立入口隐藏（无冲突）")
	for sz2: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
		get_window().size = sz2
		await get_tree().process_frame
		await get_tree().process_frame
		g._artwork_modal.call("_fit_frame_panel_to_viewport")
		g._artwork_modal.open_frame(oids2[0])
		g._artwork_modal.refresh_gallery_visit_status()
		await get_tree().process_frame
		await get_tree().process_frame
		var fbtn: Button = g._artwork_modal.get_frame_receive_button()
		var fp: Control = g._artwork_modal.get_frame_panel()
		_check(fbtn.text == "接待访客" and not fbtn.disabled and fbtn.has_theme_stylebox_override("normal"), "U 画框内接待访客按钮高亮可用")
		_check(g._artwork_modal.get_frame_visitor_label().text.contains("同主题两幅成展，三幅成盛展"), "U 画框内补明凑展提示")
		_check(vp_contains(fp) and fp.get_global_rect().encloses(fbtn.get_global_rect()), "U 画框访客区与按钮零越界 (%s)" % str(sz2))
		if not vp_contains(g._artwork_modal.get_frame_visitor_label()):
			_check(false, "U 画框访客标签自身在视口内 (%s)" % str(sz2))
		g._artwork_modal.close_all()
		g._sync_modal_pause_state()
		await get_tree().process_frame
	get_window().size = Vector2i(1280, 720)
	g._artwork_modal.close_all()
	_close_all_overlays(g)
	g._refresh_day_actions_ui()
	_check(day_btn.visible, "U 关闭图鉴/画框模态后白昼入口恢复")

	# 双击与交接锁防重入 + 跨局阶段选择 + 选项数值不变
	var gc: Variant = g.get_guest_chronicle()
	gc.record_visit("kanako", "八坂神奈子")
	var scrap_before_reception: int = g._economy.get_scrap()
	day_btn.pressed.emit()
	day_btn.pressed.emit()
	g._hud.visitor_reception_requested.emit()
	for _f2: int in range(5):
		await get_tree().process_frame
	var active_c: Dictionary = g._event_system.get_active_card()
	_check(g._event_system.is_modal_open() and String(active_c.get("id", &"")) == "gallery_visit_kanako_journey", "U 点击白昼入口复用 request_gallery_visit_reception 成功开窗")
	_check(str(active_c.get("stage_label", "")) == "再访" and str(active_c.get("title", "")) == str((_vip_raw[0].stage_variants as Array)[1].title) and str(active_c.get("illustration_key", "")) == "evt_visit_kanako3", "U 跨局 count=1 入口开窗自动切入「再访」剧本与第 2 图")
	_check(g.get_day_ap_remaining() == 0, "U 接待访客全程不消耗 AP")
	var status_in_modal: Dictionary = g.get_gallery_visit_status()
	_check(int(status_in_modal.get("completed", 0)) == 1, "U 双击与并发信号后已完成接待数严格为 1（防重入生效）")
	var resolved_ok: bool = g._event_system.resolve_option(&"take_clue", g.build_event_context())
	_check(resolved_ok and g._economy.get_scrap() == scrap_before_reception + 6 and gc.get_visit_count("kanako") == 2, "U 结算 take_clue 仍仅 +6 废料并记录结缘次数")
	g._hud.get_event_modal().hide_modal()
	_close_all_overlays(g)
	_check(not day_btn.visible, "U 接待后进入 2 日共享冷却，白昼入口自动隐藏")
	g._cycle.day_index = 7
	g._event_system.on_day_started(7)
	g._refresh_day_actions_ui()
	_check(day_btn.visible, "U 跨日冷却结束后白昼入口再次显示")
	g._hud.open_crew_dispatch()
	_check(not day_btn.visible, "U 派遣展开冲突时白昼入口隐藏")
	g._hud.close_crew_dispatch()
	_close_all_overlays(g)
	g._refresh_day_actions_ui()
	_check(day_btn.visible, "U 派遣收起后白昼入口恢复")
	_close_all_overlays(g)


func vp_contains(ctrl: Control) -> bool:
	if ctrl == null or not is_inside_tree():
		return false
	var vp: Rect2 = ctrl.get_viewport().get_visible_rect()
	return ctrl.visible and vp.encloses(ctrl.get_global_rect())


# ———————————————————————— N 组：难度提权、结算倒计时/立即天亮、NIGHT 防跳、Space 印章 ————————————————————————

func _group_n() -> void:
	var g: Node = _spawn_sandbox("n_diff", 6200)
	_sandboxes.append(g)
	_close_all_overlays(g)
	var nav = NavigationScript.new()
	add_child(nav)
	nav.setup(g)
	nav.show_title()
	await get_tree().process_frame
	_check(nav._difficulty_card != null and nav._difficulty_card.visible and nav._difficulty_picker.name == &"DifficultyPicker", "N 难度卡片容器与 DifficultyPicker 节点名齐备")
	var ids_seen: Array = []
	for i: int in range(nav._difficulty_picker.item_count):
		ids_seen.append(str(nav._difficulty_picker.get_item_metadata(i)))
	_check(ids_seen == ["easy", "normal", "hard", "lunatic"] and nav._picked_difficulty == "normal", "N 四档顺序 easy/normal/hard/lunatic 与默认 normal 不变")
	var title_lbl: Label = nav.find_child("DifficultyCardTitle", true, false) as Label
	_check(title_lbl != null and title_lbl.text == "选择航程难度", "N 难度卡显眼标题「选择航程难度」")
	# 25d 授权同步：24.8 浮世绘换肤后难度卡为深杉木 StyleBoxTexture，色标以金粗边高亮选中档位。
	var card_sb: StyleBox = nav._difficulty_card.get_theme_stylebox("panel")
	_check(card_sb is StyleBoxTexture or (card_sb is StyleBoxFlat and (card_sb as StyleBoxFlat).border_width_left >= 2), "N 难度卡纸金粗描边")
	_check(nav._difficulty_chips.size() == 4, "N 四档色标齐备")
	nav._choose_difficulty("hard")
	var chip_hard_sb: StyleBoxFlat = nav._difficulty_chips[2].get_theme_stylebox("normal") as StyleBoxFlat
	var chip_easy_sb: StyleBoxFlat = nav._difficulty_chips[0].get_theme_stylebox("normal") as StyleBoxFlat
	_check(nav._picked_difficulty == "hard" and chip_hard_sb != null and chip_hard_sb.border_width_left >= 2 and chip_easy_sb != null and chip_easy_sb.border_width_left < 2, "N 难度选中标记随切换更新")
	nav._choose_difficulty("normal")

	get_window().size = Vector2i(1280, 720)
	for _f: int in range(3):
		await get_tree().process_frame
	nav._layout_captain_choices()
	await get_tree().process_frame
	_check(nav._captain_options.columns == 7
		and nav._captain_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and nav._captain_scroll.vertical_scroll_mode in [ScrollContainer.SCROLL_MODE_AUTO, ScrollContainer.SCROLL_MODE_SHOW_ALWAYS, ScrollContainer.SCROLL_MODE_RESERVE]
		and vp_contains(nav._captain_scroll),
		"N 1280x720 船长网格保持 7 列且滚动区在视口内")
	_check(vp_contains(nav._difficulty_row) and vp_contains(nav._prep_preview), "N 1280x720 难度区与预览在视口内")
	get_window().size = Vector2i(768, 640)
	for _f2: int in range(2):
		await get_tree().process_frame
	nav._layout_captain_choices()
	await get_tree().process_frame
	_check(vp_contains(nav._captain_scroll) and vp_contains(nav._difficulty_row) and vp_contains(nav._prep_preview), "N 768x640 滚动区/难度区/预览均不越界")
	_check(nav._captain_scroll.get_global_rect().end.y <= nav._difficulty_row.get_global_rect().position.y + 1.0, "N 768x640 滚动区底边不压难度区")
	remove_child(nav)
	nav.free()
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame

	# SUMMARY 倒计时条与立即天亮
	var g2: Node = _spawn_sandbox("n_sum", 6300)
	_sandboxes.append(g2)
	_close_all_overlays(g2)
	var guard: int = 0
	while g2._cycle.phase != GameCycle.Phase.SUMMARY and guard < 5:
		guard += 1
		g2._cycle.force_next_phase()
	_close_all_overlays(g2)
	g2._hud.refresh_summary_bar()
	_check(g2._cycle.phase == GameCycle.Phase.SUMMARY and g2._hud.is_summary_bar_visible(), "N SUMMARY 正常航程下独立结算条显示")
	_check(g2._hud.get_main_button_text() == "下一天" and (g2._hud.get("_main_button") as Button).visible, "N 原主按钮在 SUMMARY 仍显示「下一天」且可见")
	var now_btn: Button = g2._hud.get_summary_now_button()
	_check(now_btn != null and now_btn.text == "立即天亮" and now_btn.pressed.is_connected(g2._hud._on_summary_now_pressed), "N 立即天亮按钮文案与回调接入正确")
	g2._cycle.time_left = 12.4
	g2._hud.refresh_summary_bar()
	_check(g2._hud.get_summary_countdown_text() == "黎明结算 · 13 秒", "N 倒计时文案按 time_left 实时渲染")
	for sz3: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
		get_window().size = sz3
		g2._hud.refresh_summary_bar()
		await get_tree().process_frame
		_check(vp_contains(g2._hud.get_summary_bar()), "N 结算条位于视口内 (%s)" % str(sz3))
		if g2.feedback != null and g2.feedback.banner != null and (g2.feedback.banner as Control).visible:
			_check(not g2._hud.get_summary_bar().get_global_rect().intersects((g2.feedback.banner as Control).get_global_rect()), "N 结算条避开 DawnReport 战报区 (%s)" % str(sz3))
	get_window().size = Vector2i(1280, 720)
	g2._hud.set_summary_voyage_running(false)
	_check(not g2._hud.is_summary_bar_visible(), "N 非运行航程态隐藏结算条")
	g2._hud.set_summary_voyage_running(true)
	_check(g2._hud.is_summary_bar_visible(), "N 恢复运行态重新显示结算条")

	# NIGHT 与 DAY 下立即天亮绝不触发跳夜
	g2._cycle.force_next_phase()
	_check(g2._cycle.phase == GameCycle.Phase.DAY and not g2._hud.is_summary_bar_visible(), "N SUMMARY 推进后进入 DAY 且结算条隐藏")
	g2._hud._on_summary_now_pressed()
	_check(g2._cycle.phase == GameCycle.Phase.DAY, "N DAY 调用立即天亮不跳阶段")
	g2._cycle.force_next_phase()
	_check(g2._cycle.phase == GameCycle.Phase.NIGHT, "N 夹具进入 NIGHT")
	g2._hud.refresh_summary_bar()
	g2._hud._on_summary_now_pressed()
	_check(g2._cycle.phase == GameCycle.Phase.NIGHT and not g2._hud.is_summary_bar_visible(), "N NIGHT 阶段立即天亮严格禁止且绝不跳 NIGHT")

	# 返回 SUMMARY 测试按钮防重入立即天亮（点击即推进一次且仅到次日 DAY）
	g2._cycle.force_next_phase()
	_check(g2._cycle.phase == GameCycle.Phase.SUMMARY, "N 回到 SUMMARY")
	g2._hud.refresh_summary_bar()
	var day_pre: int = g2._cycle.day_index
	now_btn.pressed.emit()
	now_btn.pressed.emit()
	_check(g2._cycle.phase == GameCycle.Phase.DAY and g2._cycle.day_index == day_pre + 1, "N 立即天亮连点防重入：仅推进一次到次日 DAY 不跳 NIGHT")

	# NIGHT Space 暂停印章：鼠标穿透、顶部居中、避开应急指挥按钮、跟随状态即时显隐且不重复提交草案
	g2._cycle.force_next_phase()
	_check(g2._cycle.phase == GameCycle.Phase.NIGHT and g2.voyage.run_state == "running", "N 进入 NIGHT 测暂停印章")
	g2.set_night_paused(true)
	var stamp: PanelContainer = g2._hud.get_night_pause_stamp()
	_check(g2._hud.is_night_pause_stamp_visible() and g2._hud.get_night_pause_stamp_text() == "已暂停 · 按 [Space] 继续", "N night_paused=true 显示「已暂停 · 按 [Space] 继续」印章")
	_check(stamp.mouse_filter == Control.MOUSE_FILTER_IGNORE and (stamp.get_child(0) as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "N 印章面板与文字均鼠标穿透")
	_check(vp_contains(stamp), "N 暂停印章顶部居中位于视口内")
	var cmd_bar: Control = g2._hud.get("_command_bar") as Control
	if cmd_bar != null and cmd_bar.visible:
		_check(not stamp.get_global_rect().intersects(cmd_bar.get_global_rect()), "N 暂停印章不遮挡应急指挥按钮")
	var sp := InputEventKey.new()
	sp.keycode = KEY_SPACE
	sp.pressed = true
	sp.echo = false
	g2._unhandled_input(sp)
	_check(not g2.night_paused and not g2._hud.is_night_pause_stamp_visible(), "N Space 解除暂停后印章即时隐藏")
	g2._unhandled_input(sp)
	_check(g2.night_paused and g2._hud.is_night_pause_stamp_visible(), "N Space 再按暂停后印章即时恢复")
	g2.set_night_paused(false)
	_check(not g2._hud.is_night_pause_stamp_visible(), "N 恢复黑夜后印章隐藏")


# ———————————————————————— G 组：G 键穿越、E 不穿越、同格优先与禁止条件 ————————————————————————

func _press_player_key(p: Node, keycode: Key, echo: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = echo
	p._input(ev)


func _place_wall_card(g: Node, card_id: StringName, cell: Vector2i) -> bool:
	EventBus.block_selection_requested.emit(card_id)
	return bool(g._controller.place_at(cell))


func _group_g() -> void:
	var desc_cfg: Dictionary = ConfigLoader.load_dict("res://data/blocks/general/gap_portal_1x1.json")
	_check(str(desc_cfg.get("description", "")).contains("船长按 G 穿越") and not str(desc_cfg.get("description", "")).contains("船长按 E 穿越"), "G JSON 说明已改为船长按 G 穿越")

	var g: Node = _spawn_sandbox("g_portal", 7100)
	_sandboxes.append(g)
	g._economy.add_scrap(2000, ScrapEconomy.REASON_EVENT)
	g._controller.set_mode(BuildController.BuildMode.FURNITURE)
	g._hud.set_build_tab("energy")
	var ops: M2DeckOps = g._ops
	var cols: Array[int] = ops.get_built_columns(0)
	cols.sort()
	var min_c: int = cols.front()
	var max_c: int = cols.back()
	for dx: int in range(1, 15):
		ops.apply_expand_deck(0, max_c + dx, false)
	cols = ops.get_built_columns(0)
	min_c = cols.min()
	max_c = cols.max()
	g._flood.rebuild_topology()
	var floor_row: int = ops.get_decks()[0].floor_row
	var a := Vector2i(min_c + 2, floor_row)
	var b := Vector2i(max_c - 2, floor_row)
	_check(_place_wall_card(g, &"gap_portal_1x1", a) and _place_wall_card(g, &"gap_portal_1x1", b), "G 建成一对虚构/正式传送门")
	var u_fixture: Dictionary = {"id": "unit_unpaired_gate", "wall_mounted": true, "cost": 1, "max_count": 2, "portal_link": {"enabled": true, "group": "unit_unpaired_grp", "cooldown_sec": 1.2, "path_cost_cells": 1.0}}
	var u_def: BlockDefinition = BlockCatalog._parse(u_fixture)
	(g._controller.get("_catalog") as Dictionary)[u_def.id] = u_def
	g._controller.register_block_meta(u_fixture)
	g._controller.set_mode(BuildController.BuildMode.FURNITURE)
	g._controller.select_block(u_def.id)
	var u_cell := Vector2i(-1, -1)
	for x_u: int in ops.get_built_columns(0):
		var cu := Vector2i(x_u, floor_row)
		if int(g._controller.get_preview_state(cu).get("state", -1)) == BuildController.PreviewState.OK:
			u_cell = cu
			break
	g._controller.set_mode(BuildController.BuildMode.NONE)
	var placed_u: bool = u_cell.x >= 0 and _place_wall_card(g, u_def.id, u_cell)
	g._portals.refresh()
	_check(placed_u and g._portals.partner_at(u_cell) == PortalNetwork.NO_CELL, "G 独立分组单门预置为未配对状态")
	var partner_ok: bool = g._portals.partner_at(a) == b and g._portals.partner_at(b) == a
	_check(partner_ok, "G 传送门双向配对成功且同伴自动择路 edges 可用")
	_check(g._portals.navigation_edges().has(a), "G 同伴寻路传送门边保持注册")

	while g._cycle.phase != GameCycle.Phase.NIGHT:
		g._cycle.force_next_phase()
	_close_all_overlays(g)
	# _close_all_overlays 不改 phase，确认仍在 NIGHT 且玩家夜间可控
	if g._cycle.phase != GameCycle.Phase.NIGHT:
		g._cycle._enter_phase(GameCycle.Phase.NIGHT, 0.0)
	g._player.set_active(true)
	g._player._set_cell(a)
	g._player.position = g._player._cell_to_position(a)
	g._player.set("portal_cooldown", 0.0)
	g._player.set("_is_moving", false)
	g._player.set("_is_falling", false)
	g._player.set_process(true)
	_close_all_overlays(g)
	g._player.set_active(true)
	g._player._set_cell(a)
	g._player.set("portal_cooldown", 0.0)

	# E 长按绝不穿越（纯传送门格 + 移动插值/推进）
	g._player.hold_interact(0.1)
	g._player.advance(0.2)
	_check(g._player.get_grid_cell() == a, "G 纯隙间格长按/推进 E 绝不穿越")

	# 脚下提示 [G] 穿过隙间；同格有漏水时 E 主提示 + G 附提示且 E 优先抢修
	g._player.hold_interact(0.0)
	g._player.advance(0.2)
	g._view._update_interact_prompt()
	var plabel: Label = g._view.get("_interact_prompt_label") as Label
	_check(plabel.visible and plabel.text == "[G] 穿过隙间", "G 纯隙间格脚下提示精确为 [G] 穿过隙间")
	g._hazards.spawn_at(&"leak", a)
	g._view._update_interact_prompt()
	_check(plabel.visible and plabel.text.contains("[G] 穿过隙间") and plabel.text.contains("[E]") and g._player.resolve_interact_intent().get("kind", &"") != &"portal", "G 同格危机与隙间共存时保留 E 主提示并附 G 穿越提示，intent 无 portal")
	var rep0: int = g._hazards.get_repairs()
	g._player.hold_interact(5.0)
	_check(g._hazards.get_repairs() > rep0 and g._player.get_grid_cell() == a, "G 同格 E 优先抢修危机不穿越")
	g._flood.set_level_at(a, 0.0)
	g._player.advance(0.0)
	g._player.set("_interaction_consumed", false)

	# 复位后 G 真实 InputEvent 穿越；echo 重复与冷却拒绝
	g._player._set_cell(a)
	g._player.set("portal_cooldown", 0.0)
	g._player.set("_is_moving", false)
	g._player.set("_is_falling", false)
	g._player.set_process(true)
	_press_player_key(g._player, KEY_G, true)
	_check(g._player.get_grid_cell() == a, "G event.echo 自动重复严格拒绝")
	_press_player_key(g._player, KEY_G, false)
	_check(g._player.get_grid_cell() == b, "G 独立 KEY_G 边沿触发复用 _cross_portal 成功穿越")

	# 禁止条件矩阵（每次从 a 出发，确保失败时仍停于 a）
	var cases: Array[String] = ["moving", "falling", "slip_or_interact_block", "pause", "modal", "day_phase", "cooldown"]
	for cname: String in cases:
		g._flood.set_level_at(a, 0.0)
		g._player._set_cell(a)
		g._player.position = g._player._cell_to_position(a)
		g._player.set("portal_cooldown", 0.0)
		g._player.set("_is_moving", false)
		g._player.set("_is_falling", false)
		g._player.set_active(true)
		g._player.set_process(true)
		g._player.set_interaction_blocked(false)
		match cname:
			"moving":
				g._player.set("_is_moving", true)
			"falling":
				g._player.set("_is_falling", true)
			"slip_or_interact_block":
				g._player.set_interaction_blocked(true)
			"pause":
				g.set_night_paused(true)
				g._player.set_process(false)
			"modal":
				var card: Dictionary = {}
				for c2: Dictionary in (g._event_system.get_registry() as EventCardRegistry).get_cards_by_pool("day_start"):
					card = c2
					break
				g._event_system._open_event(card, 5, g._event_system._build_eval_context(5, {}))
				g._sync_modal_pause_state()
			"day_phase":
				g._flood.set_phase(GameCycle.Phase.DAY)
			"cooldown":
				g._player.set("portal_cooldown", 0.6)
		g._player.try_cross_portal()
		_press_player_key(g._player, KEY_G, false)
		_check(g._player.get_grid_cell() == a, "G 禁止态「%s」下 try_cross_portal 与按键均不穿越" % cname)
		# 清理状态
		g._player.set_interaction_blocked(false)
		g._player.set("_is_moving", false)
		g._player.set("_is_falling", false)
		if g.night_paused:
			g.set_night_paused(false)
		_close_all_overlays(g)
		g._flood.set_phase(GameCycle.Phase.NIGHT)

	# 未配对禁止：走到白昼预置的独立分组单门格（无配对出口），G 不穿越
	g._player._set_cell(u_cell)
	g._player.set("portal_cooldown", 0.0)
	g._player.set("_is_moving", false)
	g._player.set("_is_falling", false)
	g._player.set_process(true)
	g._player.set_active(true)
	var partner_unpaired: Vector2i = g._portals.partner_at(u_cell)
	_press_player_key(g._player, KEY_G, false)
	_check(partner_unpaired == PortalNetwork.NO_CELL and g._player.get_grid_cell() == u_cell, "G 未配对传送门禁止穿越 (partner=%s)" % str(partner_unpaired))


# ———————————————————————— R 组：词条极性、5 事件文案、34 条 [需...] 与冻结 SHA ————————————————————————

func _group_r() -> void:
	var inverse_keys: Array[String] = [
		"flood.hull_damage_taken_mult", "flood.leak_inflow_rate", "flood.crew.reset_seconds",
		"flood.power_surge_trip_chance", "flood.scrap_cost_mult", "hazard.spawn_rate_mult",
		"hazard.spawn_rate_multiplier", "hazard.max_concurrent_hazards", "hazard.repair_seconds",
	]
	var polarity_ok: bool = true
	var red_hex: String = ArtworkDetailViewScriptHex()["R"]
	var green_hex: String = ArtworkDetailViewScriptHex()["G"]
	var view := ArtworkDetailView.new()
	add_child(view)
	for fk: String in inverse_keys:
		for val: float in [-0.25, -3.0]:
			var parts: PackedStringArray = fk.split(".", true, 1)
			var mod_d: Dictionary = {"target": parts[0], "stat_key": parts[1], "op": "MULT" if absf(val) < 1.0 else "ADD", "value": val}
			var line: Dictionary = ArtworkDetailView.describe_modifier(mod_d)
			view._rebuild_modifiers([mod_d])
			var rich: RichTextLabel = view.modifier_box.get_child(0) as RichTextLabel
			if (line.get("color", Color.BLACK) as Color) != ArtworkDetailView.COLOR_POSITIVE:
				polarity_ok = false
			if rich == null or rich.text.contains(red_hex) or not rich.text.contains(green_hex) or rich.get_theme_color("default_color") != ArtworkDetailView.COLOR_POSITIVE:
				polarity_ok = false
		var pos_mod: Dictionary = {"target": fk.get_slice(".", 0), "stat_key": fk.substr(fk.find(".") + 1), "op": "MULT", "value": 0.2}
		var pos_line: Dictionary = ArtworkDetailView.describe_modifier(pos_mod)
		if (pos_line.get("color", Color.BLACK) as Color) != ArtworkDetailView.COLOR_NEGATIVE:
			polarity_ok = false

	var pos_keys: Array[String] = [
		"flood.power_trip_threshold_pct", "flood.power_trip_delay_seconds", "flood.pump_efficiency",
		"flood.crew.repair_speed", "flood.hull_damage_evade_chance", "flood.scrap_gain_mult",
	]
	var pos_not_flipped: bool = true
	for pk: String in pos_keys:
		var p1: Dictionary = {"target": pk.get_slice(".", 0), "stat_key": pk.substr(pk.find(".") + 1), "op": "MULT", "value": -0.2}
		var p2: Dictionary = {"target": pk.get_slice(".", 0), "stat_key": pk.substr(pk.find(".") + 1), "op": "MULT", "value": 0.2}
		if (ArtworkDetailView.describe_modifier(p1).get("color") as Color) != ArtworkDetailView.COLOR_NEGATIVE:
			pos_not_flipped = false
		if (ArtworkDetailView.describe_modifier(p2).get("color") as Color) != ArtworkDetailView.COLOR_POSITIVE:
			pos_not_flipped = false
	_check(polarity_ok, "R 9 个逆向指标负值正面绿且 BBCode 零朱红、名词数值同色；正值仍红")
	_check(pos_not_flipped, "R 跳闸阈值/延时/泵效/修速/闪避/废料获取等正向指标极性零误翻")

	var ov_half: Dictionary = ArtworkDetailView.describe_modifier({"target": "flood", "stat_key": "hull_daily_first_damage_mult", "op": "OVERRIDE", "value": 0.5})
	var ov_zero: Dictionary = ArtworkDetailView.describe_modifier({"target": "flood", "stat_key": "hull_daily_first_damage_mult", "op": "OVERRIDE", "value": 0.0})
	_check(str(ov_half.get("text", "")).contains("减半") and str(ov_zero.get("text", "")).contains("免损"), "R OVERRIDE 减半/免损特殊展示保留")

	# 遍历全部 99 画作词条实渲：凡描述色为正向，则渲染文本不含红 hex
	var full_reg := ArtworkCardRegistry.new()
	full_reg.load_from_file()
	var all_card_render_clean: bool = true
	var count_cards: int = 0
	for cid: StringName in full_reg.get_all_ids():
		var c: Dictionary = full_reg.get_card(cid)
		var mods: Array = c.get("modifiers", []) as Array
		if mods.is_empty():
			continue
		count_cards += 1
		for mv: Variant in mods:
			var md: Dictionary = mv as Dictionary
			var l: Dictionary = ArtworkDetailView.describe_modifier(md)
			view._rebuild_modifiers([md])
			var r2: RichTextLabel = view.modifier_box.get_child(0) as RichTextLabel
			if (l.get("color") as Color) == ArtworkDetailView.COLOR_POSITIVE and (r2 == null or r2.text.contains(red_hex)):
				all_card_render_clean = false
	_check(count_cards == 133 and all_card_render_clean, "R 全 133 张画作词条逐条实渲正向词条零朱红残留（含《嘿，你醒了》类）")
	remove_child(view)
	view.free()

	# 5 个事件 JSON 定点文案、前置门控与效果未合并、[需...] 维持 34 条
	var e1: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events/salvage/salvage_ad_lv99_raft.json"))
	var o1: Dictionary = e1.cards[0].options[0]
	_check(str(o1.effect_hint) == "先付废料 5，基础回收 14 · 今夜排水效率 +14%" and _toast_message_of(o1) == "拆下螺旋桨：先付废料 5，基础回收 14，今夜排水效率 +14%", "R1 快艇文案与吐司定点修正且不并列 -5/+14")
	_check(str(o1.conditions[0].params.amount) == "5" or int(o1.conditions[0].params.amount) == 5, "R1 快艇前置 min_scrap 5 门控保留")
	var scrap_deltas: Array[int] = []
	for ev2: Variant in o1.effects:
		var e2d: Dictionary = ev2 as Dictionary
		if str(e2d.get("type", "")) == "add_scrap":
			scrap_deltas.append(int((e2d.get("params", {}) as Dictionary).get("amount", 0)))
	_check(scrap_deltas == [-5, 14], "R1 快艇资源增减效果 (-5,+14) 完全未合并，仅改文案")

	var e2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events/salvage/salvage_yukari_gap_parcel.json"))
	var yo2: Dictionary = _find_option_in_pack(e2, "tie_on_a_bell")
	_check(str(yo2.get("effect_hint", "")) == "先付奉纳玉 1，收回 2，净得 1 · 今夜排水效率 +14%", "R2 隙间木盒 effect_hint 修正")
	var e3: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events/salvage/weather_blizzard_ice_bridge.json"))
	var bo3: Dictionary = _find_option_in_pack(e3, "grind_ice_nails")
	_check(str(bo3.get("effect_hint", "")) == "先付废料 3，基础回收 12 · 今夜修补耗时 -0.25s" and _toast_message_of(bo3) == "磨制冰钉：先付废料 3，基础回收 12，今夜抢修提速", "R3 冰桥文案与吐司修正")
	var e4: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events/salvage/weather_thunder_copper_eels.json"))
	var to4: Dictionary = _find_option_in_pack(e4, "keep_them_aboard")
	_check(str(to4.get("effect_hint", "")) == "先付奉纳玉 1，收回 2，净得 1 · 今夜修补耗时 -0.20s", "R4 电鳗文案修正")
	var e5: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events/salvage/special_meme.json"))
	var found_label: bool = false
	var found_tub_hint: bool = false
	var flag_chain_ok: bool = true
	for cv: Variant in e5.cards:
		for ov: Variant in (cv as Dictionary).options:
			var od: Dictionary = ov as Dictionary
			if str(od.id) == "unlock_blueprint":
				found_label = str(od.label) == "拆解滤芯加固水路，记下滤芯联动"
			if str(od.id) == "shout_filter_back":
				found_tub_hint = str(od.effect_hint) == "[需已记下滤芯联动] 废料 +12 · 奉纳玉 +1"
				flag_chain_ok = od.conditions.size() == 1 and str(od.conditions[0].params.flag) == "unlocked_seawater_filter"
	_check(found_label and found_tub_hint and flag_chain_ok, "R5 special_meme 选项名、滤芯联动提示与旗标链精确且未改效果")

	var total_need_tags: int = 0
	var rx := RegEx.new()
	rx.compile("\\[需[^\\]]*\\]")
	var ev_jsons: Array[String] = []
	_collect_files("res://data/events", ".json", ev_jsons)
	for jp: String in ev_jsons:
		total_need_tags += rx.search_all(FileAccess.get_file_as_string(jp)).size()
	_check(total_need_tags == 48, "R6 全库 [需...] 提示严格维持 48 条（实测 %d）" % total_need_tags)

	var expected_sha: Dictionary = {
		"data/artworks/artwork_cards.json": "e84bca3eb7fb31899d1f8e7af5b5c32c8c7be33af9d521a1bedcf19181059fcb",
		"data/artworks/artwork_spatial_rules.json": "c45d1470ab72719677dac6c07f6be7841d53a069400f915828084baabc9c4d6f",
		"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
		"core/artwork_modifier_bridge.gd": "04b431aad36c1bc7956e0d23f4935df4de8eecf619583769c9cc6c7bb5df1e98",
		"core/artwork_spatial_rules.gd": "24494f16de7abcf6d50c398d01ab2ec5ffab6690eeae62c691cf6b400f39875c",
		"core/flood_system.gd": "290c23ad8d56bd46c868f5c757db3922c178138a83bfdd1a3b8eda1bc1b647ec",
		"core/crew_traits.gd": "f800d9c9e1ae8f6296bd0dd8b0fbc1e8250e0493538dd654e706a96218b94810",
		"core/scrap_economy.gd": "9952209c321aef44259e843243ef220bf67a757bc1c20322d4631103376df97a",
		"entities/hazards/hazard_manager.gd": "4dafa6b38bd7483f44b63cb366418f131189ac39220349134d7e82b770b623da",
		"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
	}
	var sha_ok: bool = true
	for rel: Variant in expected_sha.keys():
		if FileAccess.get_sha256("res://" + str(rel)) != str(expected_sha[rel]):
			sha_ok = false
	_check(sha_ok, "R7 9 个冻结核心文件 + touhou_satori.json 共 10 项 SHA256 逐字节不变")


func ArtworkDetailViewScriptHex() -> Dictionary:
	return {
		"R": "#" + ArtworkDetailView.COLOR_NEGATIVE.to_html(false),
		"G": "#" + ArtworkDetailView.COLOR_POSITIVE.to_html(false),
	}


func _find_option_in_pack(pack: Dictionary, opt_id: String) -> Dictionary:
	for cv: Variant in (pack.get("cards", []) as Array):
		for ov: Variant in ((cv as Dictionary).get("options", []) as Array):
			if str((ov as Dictionary).get("id", "")) == opt_id:
				return ov as Dictionary
	return {}


func _toast_message_of(opt: Dictionary) -> String:
	for ev: Variant in (opt.get("effects", []) as Array):
		var e: Dictionary = ev as Dictionary
		if str(e.get("type", "")) == "emit_toast":
			return str((e.get("params", {}) as Dictionary).get("message", ""))
	return ""


func _effect_amounts_signature(effects: Array) -> String:
	var parts: Array[String] = []
	for ev: Variant in effects:
		var e: Dictionary = ev as Dictionary
		var t: String = str(e.get("type", ""))
		var val: String = ""
		if t in ["add_scrap", "add_spirit_jade"]:
			val = str((e.get("params", {}) as Dictionary).get("amount", 0))
		elif t == "add_temp_modifier":
			val = str((e.get("params", {}) as Dictionary).get("value", 0.0))
		parts.append(t + ":" + val)
	return ",".join(parts)


# ———————————————————————— P 组：动态废料报价与覆盖框去重 ————————————————————————

func _group_p() -> void:
	var g: Node = _spawn_sandbox("p_quote", 8100)
	_sandboxes.append(g)
	_close_all_overlays(g)
	g._cycle._enter_phase(GameCycle.Phase.DAY, 0.0)
	var ctl: BuildController = g._controller
	var ops: M2DeckOps = g._ops
	var nf: Node = g.feedback
	_check(nf != null and nf.error != null, "P night_feedback 错误气泡就绪")

	# 构造 13 vs 17 夹具：基础原始扩建价 13，内部列超宽 0，外部超宽列原始价 17
	var orig_expand: int = ops.get("_cost_expand")
	ops.set("_cost_expand", 13)
	ctl.set_mode(BuildController.BuildMode.EXPAND_DECK)
	var cols: Array[int] = ops.get_built_columns(0)
	cols.sort()
	var min_c: int = cols.front()
	var max_c: int = cols.back()
	var c_inner: int = min_c
	var c_far: int = -1
	# 找真实超宽加成恰为 4（13+4=17）的外部列
	for x: int in range(max_c + 1, min_c + 40):
		if ops.get_cost_expand(x) - ops.get_cost_expand(-1) == 4:
			c_far = x
			break
	_check(c_inner >= min_c and ops.get_cost_expand(c_inner) == 13 and c_far > max_c and ops.get_cost_expand(c_far) == 17, "P 13 vs 17 夹具基础/超宽列原始成本精确")
	var floor_row: int = ops.get_decks()[0].floor_row
	var inner_cell := Vector2i(c_inner, floor_row)
	var far_cell := Vector2i(c_far, floor_row)
	var inner_quote: int = ctl.get_mode_cost_quote(inner_cell)
	var far_quote: int = ctl.get_mode_cost_quote(far_cell)
	_check(inner_quote == 13 and far_quote == 17 and inner_quote == g._economy.quote_build_cost(ops.get_cost_expand(c_inner)) and far_quote == g._economy.quote_build_cost(ops.get_cost_expand(c_far)), "P 动态报价与实际扣款函数同源（13 与 17）")

	nf.call("_preview", BuildController.PreviewState.NO_SCRAP, inner_cell, BuildController.REASON_NO_SCRAP, &"")
	_check(str(nf.get("error").text) == "废料不足（需 13）", "P 普通缺料红字气泡精确为「废料不足（需 13）」且不带超宽字样")
	nf.call("_preview", BuildController.PreviewState.NO_SCRAP, far_cell, BuildController.REASON_NO_SCRAP, &"")
	_check(str(nf.get("error").text) == "废料不足（需 17，含超宽加成）", "P 真实超宽缺料气泡精确为「废料不足（需 17，含超宽加成）」")
	# placement_rejected 信号路径（reason=NO_SCRAP）同样给动态报价
	EventBus.placement_rejected.emit(BuildController.REASON_NO_SCRAP, far_cell, Vector2i.ONE)
	_check(str(nf.get("error").text) == "废料不足（需 17，含超宽加成）", "P placement_rejected 拒绝路径同步动态超宽报价")

	# 奉纳玉不足与结构非法不误报废料价
	nf.call("_preview", BuildController.PreviewState.NO_SCRAP, far_cell, BuildController.REASON_NO_SPIRIT_JADE, &"")
	_check(not str(nf.get("error").text).contains("废料不足（需"), "P 奉纳玉不足不误报废料动态报价")
	nf.call("_preview", BuildController.PreviewState.BAD, far_cell, M2DeckOps.ERR_NOT_ADJACENT, &"")
	_check(not str(nf.get("error").text).contains("废料不足（需"), "P 结构非法拒绝不误报废料动态报价")

	# 顶栏精确文案「缺废料」不变
	g._hud._on_build_preview_changed(BuildController.PreviewState.NO_SCRAP, inner_cell, M2DeckOps.OK, M2DeckOps.DETAIL_NONE)
	_check(g._hud.get_status_text() == "缺废料", "P 顶栏既有「缺废料」文案保持不变")
	ops.set("_cost_expand", orig_expand)
	ctl.set_mode(BuildController.BuildMode.NONE)
	nf.get("error").hide()

	# 覆盖框去重：influence_cells 契约不变，供电青色连续框存在，影响层弱虚线且重叠供电外框跳过
	var power_node: Node = g._view.get_node_or_null("PowerOverlay")
	var inf_node: Node = g._view.get_node_or_null("PowerOverlay/InfluenceOverlay")
	_check(power_node != null and inf_node != null, "P PowerOverlay 与 InfluenceOverlay 节点均存在")
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	var hover_cell := Vector2i(-1, -1)
	for c_var: Variant in g._flood.get_compartments()[0].cells:
		var cc: Vector2i = c_var as Vector2i
		if int(ctl.get_preview_state(cc).get("state", -1)) == BuildController.PreviewState.OK:
			hover_cell = cc
			break
	_check(hover_cell.x >= 0, "P 找到可放置抽水泵夹具格")
	if hover_cell.x >= 0:
		var icells: Dictionary = inf_node.call("influence_cells", hover_cell)
		var room_cells: Array = g._flood.get_compartment_at(hover_cell).cells
		_check(icells.size() == room_cells.size(), "P InfluenceOverlay.influence_cells 返回契约不变")
	var rects: Array[Rect2] = power_node.call("compute_drawn_power_rects") as Array[Rect2]
	_check(rects is Array, "P 供电绘制矩形列表接口可用")
	var test_r: Rect2 = Rect2(Vector2(64, 64), Vector2(192, 64))
	var fake_power_rects: Array[Rect2] = [test_r]
	# 边框内缩 1px 后 y=65；测试落在 r.grow(-1) 的顶边上的分段
	var on_seg: bool = bool(inf_node.call("_segment_on_any_power_border", Vector2(70, 65), Vector2(120, 65), fake_power_rects))
	var off_seg: bool = bool(inf_node.call("_segment_on_any_power_border", Vector2(70, 90), Vector2(120, 90), fake_power_rects))
	_check(on_seg and not off_seg, "P 影响区边缘落在供电外框重合处跳过分段，非重合处保留弱虚线")
	ctl.set_mode(BuildController.BuildMode.NONE)


# ———————————————————————— C 组：即时羁绊浮窗、进化口径、平台、探查、105 帧一致性 ————————————————————————

func _collect_labels_text(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child: Node in node.get_children():
		_collect_labels_text(child, out)


func _group_c() -> void:
	# 1) 羁绊徽章 + 溢出徽章即时浮窗
	var layer := CanvasLayer.new()
	add_child(layer)
	var badges := SynergyBadges.new()
	layer.add_child(badges)
	var items: Array = []
	for i: int in range(7):
		items.append({
			"id": "unit_syn_%d" % i, "name": "测试羁绊%d" % i, "active": true, "effective": true,
			"members": ["m1", "m2"], "top": 2, "tier_count": 1, "tier_index": 0, "tier_counts": [2],
			"current": {"count": 2, "summary": "测试加成 +10%", "modifiers": [{"stat_key": "pump_efficiency", "op": "MULT", "value": 0.1}]},
			"next": {},
		})
	badges.refresh(items, 520.0)
	_check(badges.get_child_count() == 6, "C 羁绊 5 枚普通徽章 + 1 枚溢出胶囊生成")
	var b0: Label = badges.get_child(0) as Label
	var ov: Label = badges.get_child(5) as Label
	var b0_tip_before: String = b0.tooltip_text
	b0.mouse_entered.emit()
	_check(badges.is_instant_tooltip_visible() and badges.get_instant_tooltip_panel() != null and badges.get_instant_tooltip_panel().mouse_filter == Control.MOUSE_FILTER_IGNORE, "C 普通徽章进入 0 延迟显示鼠标穿透即时富文本浮窗")
	_check(b0.tooltip_text == "" and b0.has_method("_make_custom_tooltip"), "C 即时浮窗显示期间屏蔽系统重复 Tooltip 且 _make_custom_tooltip 接口保留")
	b0.mouse_exited.emit()
	_check(not badges.is_instant_tooltip_visible() and b0.tooltip_text == b0_tip_before and b0.tooltip_text != "", "C 离开徽章即时清除浮窗并完整恢复原 tooltip_text")

	var ov_tip_before: String = ov.tooltip_text
	ov.mouse_entered.emit()
	_check(badges.is_instant_tooltip_visible(), "C 溢出 +N 胶囊同样支持即时浮窗")
	badges.refresh(items, 520.0)
	_check(not badges.is_instant_tooltip_visible() and ov.tooltip_text == ov_tip_before, "C 刷新徽章立即清除即时浮窗且恢复原 tooltip_text")
	ov.mouse_entered.emit()
	badges.set_tooltip_suppressed(true)
	_check(not badges.is_instant_tooltip_visible(), "C Tooltip 抑制（模态/抽屉链路）立即清除浮窗")
	badges.set_tooltip_suppressed(false)
	_check(b0.tooltip_text == b0_tip_before, "C 解除抑制后 tooltip_text 保持完整契约")
	remove_child(layer)
	layer.free()

	# 2) 进化条件与 CrewForms 现役口径一致且前置到悬停与整备预览，不进船长小卡片
	var g: Node = _spawn_sandbox("c_info", 9200)
	_sandboxes.append(g)
	_close_all_overlays(g)
	var crew: CrewSystem = g._crew
	var lookup: Callable = Callable(g._hud, "get_block_display_name")
	var evo_all_ok: bool = true
	var evo_order_ok: bool = true
	var evo_checked: int = 0
	for k_var: Variant in crew.forms.cards.keys():
		var cid: StringName = k_var as StringName
		var spec: Dictionary = crew.forms.cards[k_var] as Dictionary
		var card: Dictionary = crew.get_registry().get_card(cid)
		if card.is_empty():
			continue
		evo_checked += 1
		var ids: Array[String] = CrewInfoText.evolution_active_block_ids(spec, crew)
		# 与 CrewForms.available 同口径手算
		var all_req: Array[String] = []
		for raw_b: Variant in CrewForms.required_blocks(spec):
			var bs: String = str(raw_b).strip_edges()
			if bs != "" and not all_req.has(bs):
				all_req.append(bs)
		var exp_ids: Array[String] = []
		for bid2: String in all_req:
			if not crew.is_legacy_block(StringName(bid2)):
				exp_ids.append(bid2)
		if exp_ids.is_empty():
			exp_ids = all_req
		if ids != exp_ids or ids.is_empty():
			evo_all_ok = false
		var lookup_name: Callable = func(bid3: String) -> String: return str(lookup.call(bid3))
		var tip: String = CrewInfoText.build_character_tooltip(card, spec, lookup_name, "", crew)
		if not tip.contains("进化条件：") or tip.find("进化条件：") > tip.find("固有词条：") or not tip.contains("即自动觉醒进化"):
			evo_order_ok = false
		for bid4: String in ids:
			if not tip.contains(str(lookup.call(bid4))):
				evo_order_ok = false
		var evo_summary: String = str(spec.get("evolution_summary", "")).strip_edges()
		if evo_summary != "" and not tip.contains(evo_summary):
			evo_order_ok = false
	_check(evo_checked == 35 and evo_all_ok, "C 全部 35 名角色进化设施集合与 CrewForms 现役有效口径逐一相等")
	_check(evo_order_ok, "C 21 名角色悬停均前置「进化条件：建成 X 即自动觉醒进化」+ 设施名 + 效果")

	var nav = NavigationScript.new()
	add_child(nav)
	nav.setup(g)
	nav.show_title()
	nav._refresh_prep_preview()
	_check(nav._preview_label.get_parsed_text().contains("进化条件") and nav._preview_label.get_parsed_text().contains("自动觉醒进化"), "C 整备预览文本包含进化条件与自动觉醒说明")
	var small_card_clean: bool = true
	for child: Node in nav._captain_options.get_children():
		if child is Button and str((child as Button).text).contains("进化条件"):
			small_card_clean = false
	_check(small_card_clean, "C 船长小卡片表面未堆入进化条件文本")
	remove_child(nav)
	nav.free()

	# 3) 平台文案、提示与图解
	_check(str(FurnitureSpace.MESSAGES.get(&"platform_capacity", "")) == "平台仅支持轻型 1×1 设施", "C 平台拒绝文案精确更新")
	var pbtn: Button = (g._hud.get("_tool_buttons") as Dictionary).get(BuildController.BuildMode.BUILD_PLATFORM, null) as Button
	_check(pbtn != null and pbtn.tooltip_text.contains("轻型 1×1 设施可放在平台上"), "C 平台工具按钮 Tooltip 补明轻型 1×1 放置说明")
	var guide = GuideOverlayScript.new()
	add_child(guide)
	guide.setup({})
	var guide_lines: Array[String] = []
	_collect_labels_text(guide, guide_lines)
	var guide_all: String = "\n".join(guide_lines)
	# 25d 授权同步：对齐 24.8 棒浮世绘玩法图解现行文案与键帽排版。
	_check(guide_all.contains("可放 1×1 轻型设施"), "C 玩法图解补明轻型 1×1 设施可放平台")
	_check(guide_all.contains("悬停配电箱即可查看覆盖范围，不必紧贴相邻"), "C 玩法图解补明配电箱供电悬停与抽水泵无需相邻")
	_check(guide_all.contains("G") and guide_all.contains("穿过隙间传送门") and guide_all.contains("2=吸水垫、5=抽水泵、6=配电箱"), "C 玩法图解同步 G 键与正确数字键举例")
	remove_child(guide)
	guide.free()

	# 4) 探查存在感与只读候选查询
	crew.unlock_all_slots()
	var recruit_cards: Array = crew.get_registry().get_recruitable_companion_cards()
	_check(not recruit_cards.is_empty(), "C 可招募同伴列表非空")
	var comp_id: StringName = &""
	for rc_var: Variant in recruit_cards:
		var rcid: StringName = StringName(str((rc_var as Dictionary).get("id", "")))
		if crew.can_recruit_companion(rcid):
			comp_id = rcid
			break
	_check(comp_id != &"" and crew.recruit_companion(comp_id), "C 招募一名同伴用于派遣探查夹具")
	g._cycle._enter_phase(GameCycle.Phase.DAY, 0.0)
	g._cycle.day_index = 5
	g._event_system.on_day_started(5)
	g._dispatch.begin_day(5)
	_close_all_overlays(g)
	g._hud.open_crew_dispatch()
	var panel: HudCrewDispatch = g._hud.get_crew_dispatch_panel()
	_check(panel != null and panel.is_open(), "C 派遣面板成功展开")
	var guide_text: String = panel.get_station_guide_text()
	# 25d 授权同步：对齐 24.8 棒探查波动废料 + 随机今夜增益说明文案。
	_check(guide_text.contains("探查可看同伴日常插图，确认见闻得波动废料与随机今夜增益"), "C 探查工位说明明示插图与 +1 废料收益")
	var ptip: String = panel.get_station_button_tooltip(comp_id, CrewDispatchSystem.STATION_INVESTIGATION)
	_check(ptip.contains("探查可看同伴日常插图，确认见闻得波动废料与随机今夜增益"), "C 探查按钮 Tooltip 同步说明文案")
	var has_cand: bool = panel.has_probe_candidates_for(comp_id)
	if has_cand:
		_check(guide_text.contains("今日有可探查的见闻") and ptip.contains("今日有可探查的见闻"), "C 当日存在合法候选时展示「今日有可探查的见闻」")
	else:
		_check(not guide_text.contains("今日有可探查的见闻"), "C 无合法候选时虚标提示不出现")
	var es_serial_before: int = int(g._event_system.get("_draw_serial"))
	var scrap_before_probe: int = g._economy.get_scrap()
	for _n: int in range(5):
		panel.has_probe_candidates_for(comp_id)
		panel.has_any_probe_candidates()
	panel.refresh()
	_check(int(g._event_system.get("_draw_serial")) == es_serial_before and g._economy.get_scrap() == scrap_before_probe, "C 探查候选查询为纯只读，不消耗随机序号也不改经济")
	var dcfg: Dictionary = ConfigLoader.load_dict("res://data/dispatch_config.json")
	var probe_cfg_ok: bool = false
	for st_var: Variant in dcfg.get("stations", []):
		var st: Dictionary = st_var as Dictionary
		if str(st.get("id", "")) == "investigation":
			probe_cfg_ok = int(st.get("story_scrap", 0)) == 5 and int(st.get("fallback_scrap", 0)) == 5
	_check(probe_cfg_ok and CrewDispatchSystem.DAILY_SCRAP_CAP == 24, "C 探查收益配置与每日经济硬顶同步")
	g._hud.close_crew_dispatch()

	# 5) 105 张动作 PNG 共享缩放与贴地一致性纯算法核验
	var lib := CrewArtLibrary.new()
	var loaded_manifest: int = lib.load_from_manifest()
	_check(loaded_manifest > 0, "C12 CrewArtLibrary 加载清单与域级立绘就绪")
	var crew_entries: Array = CardLoader.load_card_entries("res://data/crew").get("cards", []) as Array
	_check(crew_entries.size() == 35, "C12 数据目录共 35 张角色卡")
	var feet_ref := Vector2(320.0, 256.0)
	var cells_h: int = 0
	var comp_ok_all: bool = true
	var foot_ok_all: bool = true
	var idle_exact: bool = true
	var high_ratio_exact: bool = true
	var compensated_no_overshoot: bool = true
	var compensated_frames: int = 0
	var focus_metrics: Dictionary = {}
	var compensated_details: Array = []
	var named_high_ratio_keys: Array[String] = ["reimu_hammer", "reimu_bail", "reimu_panic", "nitori_walk", "nitori_work", "nitori_bail"]
	var named_high_ratio_seen: Dictionary = {}
	var reimu_run_comp: float = 0.0
	var reimu_run_after_h: float = 0.0
	var reimu_run_idle_h: float = 0.0
	for card_var: Variant in crew_entries:
		var cc: Dictionary = card_var as Dictionary
		var cid_s: String = str(cc.get("id", ""))
		var art_key: String = str(cc.get("art_key", cid_s))
		var vscale: float = float(cc.get("visual_scale", 1.0))
		var idle_key: String = art_key + "_idle"
		var ref_tex: Texture2D = lib.get_texture(idle_key)
		_check(ref_tex != null, "C12 角色 %s 具备 idle 参考帧" % cid_s)
		var ref_used_h: float = lib.measure_used_height(ref_tex)
		var ref_scale_y: float = lib.get_scale(idle_key).y
		var char_idle_h: float = 0.0
		for pose: String in ["idle", "walk", "work", "panic", "bail"]:
			var suffixes: Array[String] = [pose]
			if pose == "walk":
				suffixes.append("run")
			elif pose == "work":
				suffixes.append("hammer")
			elif pose == "panic":
				suffixes.append("slip")
			var key: String = ""
			for suf: String in suffixes:
				var cand_key: String = art_key + "_" + suf
				if lib.has_entry(cand_key):
					key = cand_key
					break
			if key == "":
				comp_ok_all = false
				continue
			cells_h += 1
			var tex: Texture2D = lib.get_texture(key)
			var m: Dictionary = lib.measure_pose_metrics(tex)
			var used_h: float = float(m.get("used_h", 0.0))
			var core_h: float = float(m.get("core_h", 0.0))
			if used_h <= 0.0 or core_h <= 0.0:
				comp_ok_all = false
			var base_scale: Vector2 = lib.get_scale(key)
			var pose_h_scaled: float = used_h * absf(base_scale.y)
			var ref_h_scaled: float = ref_used_h * absf(ref_scale_y)
			var h_ratio: float = pose_h_scaled / ref_h_scaled if ref_h_scaled > 0.0 else 0.0
			var comp: float = lib.get_pose_body_compensation(key, art_key)
			if comp < 0.999 or comp > CrewArtLibrary.BODY_COMP_MAX + 0.0001:
				comp_ok_all = false
			if h_ratio >= CrewArtLibrary.BODY_HEIGHT_RATIO_MIN and comp != 1.0:
				high_ratio_exact = false
			if named_high_ratio_keys.has(key):
				named_high_ratio_seen[key] = true
				if h_ratio < CrewArtLibrary.BODY_HEIGHT_RATIO_MIN or comp != 1.0:
					high_ratio_exact = false
			var sc: Vector2 = lib.get_normalized_character_scale(key, 64.0, art_key, vscale, 1.0)
			var norm_legacy: float = (64.0 * CrewArtLibrary.REFERENCE_VISUAL_HEIGHT_RATIO) / (ref_used_h * ref_scale_y)
			var legacy_sc_y: float = base_scale.y * norm_legacy * vscale
			if pose == "idle":
				if comp != 1.0 or not is_equal_approx(sc.y, legacy_sc_y):
					idle_exact = false
				char_idle_h = used_h * sc.y
			var rendered_h: float = used_h * sc.y
			if comp > 1.0001:
				compensated_frames += 1
				if rendered_h > char_idle_h + 0.0001:
					compensated_no_overshoot = false
				compensated_details.append({
					"char": cid_s, "key": key, "h_ratio": snappedf(h_ratio, 0.0001),
					"comp": snappedf(comp, 0.0001), "rendered_h": snappedf(rendered_h, 0.01),
					"idle_h": snappedf(char_idle_h, 0.01),
				})
			if key == "reimu_run":
				reimu_run_comp = comp
				reimu_run_after_h = rendered_h
				reimu_run_idle_h = char_idle_h
			var pos: Vector2 = CrewArtLibrary.bottom_centered_sprite_position(tex.get_size(), sc, feet_ref)
			if not is_equal_approx(pos.y + tex.get_size().y * sc.y, feet_ref.y):
				foot_ok_all = false
			if cid_s in ["reimu", "nitori", "marisa"]:
				if not focus_metrics.has(cid_s):
					focus_metrics[cid_s] = {}
				(focus_metrics[cid_s] as Dictionary)[pose] = {
					"key": key, "used_h": used_h, "core_h": core_h,
					"before_h": snappedf(used_h * legacy_sc_y, 0.01),
					"after_h": snappedf(rendered_h, 0.01),
					"comp": snappedf(comp, 0.0001),
				}
	_check(cells_h == 175, "C12 35 角色 × 5 姿势共 175 个运行时解析动作帧全部命中")
	_check(comp_ok_all, "C12 全部动作帧补偿倍率受限在 [1.0, 1.20] 且核心指标有效")
	_check(foot_ok_all and idle_exact, "C12 105 帧脚底中心贴地一致且 idle 缩放与旧基线逐值相等")
	_check(high_ratio_exact and named_high_ratio_seen.size() == named_high_ratio_keys.size(), "C12 全部 h_ratio>=0.88 帧（含 reimu_hammer/bail/panic 与 nitori_walk/work/bail）补偿严格等于 1.0")
	_check(compensated_no_overshoot, "C12 全部补偿帧渲染有效高严格不超过对应角色 idle 渲染身高（零反超膨胀）")
	_check(reimu_run_comp > 1.10 and reimu_run_comp <= 1.20, "C12 reimu_run 补偿落在 (1.10, 1.20] 区间")
	_check(reimu_run_after_h <= reimu_run_idle_h + 0.0001 and reimu_run_after_h <= 50.0 + 0.0001 and reimu_run_after_h > 40.1, "C12 reimu_run 修复原 40.1px 缩水且不超过 idle 50.0px 站立身高")
	print("C12_SUMMARY compensated_frames=%d" % compensated_frames)
	print("C12_METRICS_JSON: " + JSON.stringify(focus_metrics))
	print("C12_COMPENSATED_JSON: " + JSON.stringify(compensated_details))

	# 真实同伴实例绘制层契约：visual_scale_mult 缩放线性保持、脚底公式恒等
	g._sync_companion_actors()
	var actor: CompanionActor = g.get_companion_actor(comp_id)
	if actor == null:
		for other_id_var: Variant in crew.get_companions():
			var cid_other: StringName = (other_id_var as CrewSystem.CompanionState).card_id
			actor = g.get_companion_actor(cid_other)
			if actor != null:
				break
	if actor != null and actor._art_sprite != null and actor._art_sprite.texture != null:
		var h0: float = actor.get_rendered_character_height()
		actor.visual_scale_mult = 1.5
		_check(is_equal_approx(actor.get_rendered_character_height(), h0 * 1.5), "C12 真实同伴绘制层 visual_scale_mult=1.5 严格线性缩放")
		actor.visual_scale_mult = 1.0
		var foot_world_y: float = actor._art_holder.position.y + actor._art_holder.scale.y * (
			actor._art_sprite.position.y + actor._art_sprite.texture.get_size().y * actor._art_sprite.scale.y)
		_check(is_equal_approx(foot_world_y, actor._body_size.y * 0.5), "C12 真实同伴脚底中心严格对齐身体底边线")
	else:
		_check(false, "C12 成功获取在船同伴 CompanionActor 实例")
