extends Node
## 第 21b 棒专项：双卡 HUD/账本/预警时钟/布局/选舱隔离与双档快照往返。

const SANDBOX: PackedScene = preload("res://scenes/m2_sandbox.tscn")
const IDS: Array[String] = [
	"calm" + "_swell", "rogue" + "_wave", "thunder" + "storm", "reef" + "_scrape",
]

var _passed: int = 0
var _failed: int = 0
var _tmp_files: Array[String] = []
var _frame_clicks: int = 0


func _ready() -> void:
	get_tree().create_timer(230.0).timeout.connect(func() -> void:
		printerr("WATCHDOG hud_save21b timeout")
		get_tree().quit(2))
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _tmp_path(tag: String) -> String:
	var p := OS.get_temp_dir().path_join("b21b_hud_%s_%d_%d.json" % [tag, OS.get_process_id(), _tmp_files.size()])
	_tmp_files.append(p)
	_tmp_files.append(p + ".bak")
	_tmp_files.append(p + ".tmp")
	return p


func _spawn(seed_value: int, diff: String = "normal") -> Node:
	var g: Node = SANDBOX.instantiate()
	g.launch_seed = seed_value
	g.launch_difficulty_id = diff
	g.artwork_gallery_path = _tmp_path("gal")
	g.formal_save_path = _tmp_path("save")
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	g._hazards.set_process(false)
	g._player.set_process(false)
	g._cycle.set_process(false)
	return g


func _run() -> void:
	_test_weather_label_tooltip_and_ledger()
	_test_warning_sim_clock_and_layouts()
	await _test_artwork_selection_isolation()
	_test_formal_and_live_snapshots()
	for p: String in _tmp_files:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	get_window().size = Vector2i(1280, 720)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_weather_label_tooltip_and_ledger() -> void:
	var g := _spawn(61001)
	var w: WeatherSystem = g._weather
	var hud: SandboxHud = g._hud
	check("单卡白昼标题/Tooltip 旧格式兼容", hud.get_weather_label_text().contains("今晚海况：") and hud.get_weather_tooltip_text() != "")
	g._cycle.day_index = 12
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._sync_voyage()
	w.override_forecast_pair(StringName(IDS[1]), StringName(IDS[2])) # 巨浪主、雷暴副
	hud._refresh_weather_label()
	var name_a: String = str(w.get_registry().get_card(StringName(IDS[1])).name)
	var name_b: String = str(w.get_registry().get_card(StringName(IDS[2])).name)
	check("双卡白昼标题为 A+B 且 Tooltip 读复合有效参数", hud.get_weather_label_text().contains("今晚海况：" + name_a + "+" + name_b) and hud.get_weather_tooltip_text().contains("跳闸线修正 -20%") and hud.get_weather_tooltip_text().contains("1 处") and not hud.get_weather_tooltip_text().contains("-30%"))
	g._cycle.force_next_phase()
	check("双卡夜间标题为 复合海况：A+B", hud.get_weather_label_text().contains("复合海况：" + name_a + "+" + name_b))

	var ledger = g._ledger
	ledger.refresh_now()
	var rows: Array[Dictionary] = ledger.get_cached_rows()
	var groups: Dictionary = {}
	var r1: Dictionary = {}
	var r18: Dictionary = {}
	for r: Dictionary in rows:
		groups[str(r.group)] = true
		if int(r.index) == 1:
			r1 = r
		elif int(r.index) == 18:
			r18 = r
	var all_ledger_text := ""
	for r2: Dictionary in rows:
		all_ledger_text += "%s | %s | %s\n" % [str(r2.name), str(r2.value), str(r2.detail)]
	check("账本保持 7 组 28 行", rows.size() == 28 and groups.size() == 7)
	check("账本第 1 行去公式残渣改为人话说明", not str(r1.detail).contains("clamp(") and str(r1.detail).contains("最低 4 点"))
	check("雷暴作副卡时第 18 行含双卡名/露天列数/实时雨量", str(r18.value).contains(name_a) and str(r18.value).contains(name_b) and str(r18.value).contains("列露天") and str(r18.value).contains("%.2f" % g._flood.get_exposed_roof_rain_vol_per_sec()))

	w.deactivate_night()
	w.override_forecast_pair(StringName(IDS[2]), StringName(IDS[1])) # 雷暴主、巨浪副
	w.activate_night(12)
	hud._on_weather_state_changed(true, StringName(IDS[2]), w.get_active_card())
	ledger.refresh_now()
	var r18_rev := ""
	for r3: Dictionary in ledger.get_cached_rows():
		if int(r3.index) == 18:
			r18_rev = str(r3.value)
	check("雷暴作主卡时第 18 行同样含双卡与雨量", r18_rev.contains(name_a) and r18_rev.contains(name_b) and r18_rev.contains("列露天"))

	var f_btn_txt := hud.get("_command_focus_btn") as Button
	var p_btn_txt := hud.get("_command_power_btn") as Button
	var u_lbl_txt := hud.get("_command_uses_label") as Label
	check("指挥条真实控件接口存在（无中文替代回退）", f_btn_txt != null and p_btn_txt != null and u_lbl_txt != null and hud.has_method("get_command_feedback_text"))
	var ui_all: String = all_ledger_text + "\n" + hud.get_weather_label_text() + "\n" + hud.get_weather_tooltip_text() + "\n" + hud.get_space_warning_text() + "\n" + (f_btn_txt.text if f_btn_txt != null else "") + " " + (p_btn_txt.text if p_btn_txt != null else "") + " " + (u_lbl_txt.text if u_lbl_txt != null else "") + " " + hud.get_command_feedback_text()
	var banned: Array[String] = ["inflow_factor", "电网负担", "MULT", "ADD", "OVERRIDE", "crew_capacity", "ERR_"]
	var clean_ui := true
	for tok: String in banned + IDS:
		if ui_all.contains(tok):
			clean_ui = false
	if ui_all.to_lower().contains("vol"):
		clean_ui = false
	check("全玩家可见账本/海况/预警/指挥文本零禁词与内部天气 ID", clean_ui)
	g.free()


func _test_warning_sim_clock_and_layouts() -> void:
	var g := _spawn(62001)
	g._weather.override_forecast(StringName(IDS[1]))
	g._cycle.force_next_phase()
	var w: WeatherSystem = g._weather
	for i: int in range(52):
		w.tick(0.1)
	var hud: SandboxHud = g._hud
	hud.advance_structured_warnings(0.0)
	check("5s 空间预警面板可见且鼠标穿透", hud.is_space_warning_visible() and hud.get_space_warning_panel().mouse_filter == Control.MOUSE_FILTER_IGNORE and not hud.get_space_warning_text().is_empty())
	var rem0 := float(w.get_structured_warnings()[0].remaining_sec)
	g.set_night_paused(true)
	g._process(2.0)
	hud.advance_structured_warnings(0.0)
	var rem_paused := float(w.get_structured_warnings()[0].remaining_sec)
	check("夜间暂停时结构化预警不消失且 sim_dt 倒计时冻结", hud.is_space_warning_visible() and is_equal_approx(rem0, rem_paused))
	g.set_night_paused(false)
	g.night_speed_mult = 2.0
	var sim_dt_2x: float = g.get_effective_sim_dt(0.5)
	w.tick(sim_dt_2x)
	hud.advance_structured_warnings(sim_dt_2x)
	var rem_2x := float(w.get_structured_warnings()[0].remaining_sec)
	check("2x 倍速下预警倒计时同步模拟秒减少", is_equal_approx(sim_dt_2x, 1.0) and absf((rem_paused - rem_2x) - 1.0) < 0.02)
	g.night_speed_mult = 1.0
	hud._on_weather_warning("旧提示接口测试", w.get_active_card_id(), 3.0)
	hud._tick_weather_warning(1.5)
	var legacy_mid := hud.is_weather_warning_visible()
	hud._tick_weather_warning(1.6)
	check("原 _tick_weather_warning(delta) 临时提示接口完整保留", legacy_mid and not hud.is_weather_warning_visible())

	# 让水电/倾覆相关 AlertBanner 也处于显示态，检验顶栏多层避让
	g._hud.set("_alert_tripped", true)
	g._hud.call("_refresh_alert")
	for vp_size: Vector2i in [Vector2i(1280, 720), Vector2i(768, 640)]:
		get_window().size = vp_size
		for i2: int in range(2):
			await get_tree().process_frame
		g._hud.call("_refresh_alert")
		hud.advance_structured_warnings(0.0)
		hud.refresh_command_bar()
		hud.call("_layout_command_bar")
		var vp_rect := get_viewport().get_visible_rect()
		var space_r: Rect2 = hud.get_space_warning_panel().get_global_rect()
		var cmd_r: Rect2 = (hud.get("_command_bar") as Control).get_global_rect()
		var alert_r: Rect2 = (hud.get("_alert_label") as Control).get_global_rect()
		var legacy_r: Rect2 = (hud.get("_weather_warning_label") as Control).get_global_rect()
		var weather_lbl = hud.get("_weather_label") as Control
		var diff_lbl = hud.get("_difficulty_label") as Control
		var weather_r: Rect2 = weather_lbl.get_global_rect() if weather_lbl != null and weather_lbl.visible else Rect2()
		var diff_r: Rect2 = diff_lbl.get_global_rect() if diff_lbl != null and diff_lbl.visible else Rect2()
		var all_in := vp_rect.encloses(space_r) and vp_rect.encloses(cmd_r) and space_r.size.x > 0.0 and cmd_r.size.y > 0.0
		var space_vis: bool = hud.get_space_warning_panel().is_visible_in_tree()
		var no_overlap := (not weather_r.intersects(cmd_r)) and (not diff_r.intersects(cmd_r)) \
			and ((not space_r.intersects(cmd_r)) and (not space_r.intersects(alert_r)) and (not space_r.intersects(legacy_r)) and (not weather_r.intersects(space_r)) and (not diff_r.intersects(space_r)) if space_vis else true)
		var toggle = g._ledger.get("_toggle_button") as Control
		if toggle != null and toggle.is_visible_in_tree():
			no_overlap = no_overlap and not toggle.get_global_rect().intersects(space_r) and not toggle.get_global_rect().intersects(weather_r)
		if not (all_in and no_overlap):
			printerr("LAYOUT_DBG ", vp_size, " vp=", vp_rect, " space=", space_r, " cmd=", cmd_r, " alert=", alert_r, " legacy=", legacy_r, " weather=", weather_r, " diff=", diff_r, " flags=", [all_in, no_overlap])
		check("分辨率 %dx%d 下空间预警/指挥条/顶栏/账本入口无遮挡且不越界" % [vp_size.x, vp_size.y], all_in and no_overlap)
	g.free()


func _test_artwork_selection_isolation() -> void:
	await get_tree().process_frame
	var g := _spawn(63001)
	g._economy.add_scrap(500, &"test_setup")
	var ctl: BuildController = g._controller
	var placed_cell := Vector2i(-1, -1)
	var frame_id := -1
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	if ctl.select_block(&"art_frame_2x1"):
		for x: int in range(3, 12):
			var c := Vector2i(x, 8)
			if ctl.place_at(c):
				placed_cell = c
				break
	ctl.cancel_tool()
	if placed_cell.x < 0:
		# 挂墙行兜底再试一次
		ctl.set_mode(BuildController.BuildMode.FURNITURE)
		ctl.select_block(&"art_frame_2x1")
		for x2: int in range(3, 12):
			if ctl.place_at(Vector2i(x2, 7)):
				placed_cell = Vector2i(x2, 7)
				break
		ctl.cancel_tool()
	for occ: GridModel.Occupant in g._grid.get_occupants_at(placed_cell):
		if g._artworks.is_art_frame(occ.id):
			frame_id = occ.id
	check("画框放置测试准备成功", frame_id != GridModel.NO_OCCUPANT)
	if frame_id == GridModel.NO_OCCUPANT:
		g.free()
		return
	g._artwork_interaction.frame_clicked.disconnect(g._on_artwork_frame_clicked)
	g._artwork_interaction.frame_clicked.connect(_on_spy_frame)
	g._cycle.force_next_phase() # NIGHT
	g._camera.snap_to_target()
	var center_w: Vector2 = g._grid.cell_to_world_center(placed_cell + Vector2i(1, 0))
	var screen_p: Vector2 = g._camera.world_to_screen(g._view.to_global(center_w))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen_p
	var probe: int = g._artwork_interaction.probe_frame_at(screen_p)
	_frame_clicks = 0
	g._artwork_interaction._unhandled_input(click)
	var normal_click_ok: bool = _frame_clicks == 1 and not g._is_artwork_interaction_blocked()
	g.set_night_paused(true)
	g._artwork_interaction._unhandled_input(click)
	var paused_click_ok: bool = _frame_clicks == 2 and not g._is_artwork_interaction_blocked()
	g.set_night_paused(false)
	check("普通夜间与普通夜停态画框点击照常（兼容 test_baton5）", normal_click_ok and paused_click_ok and probe == frame_id)

	g._crew.unlock_all_slots()
	g._crew.recruit_companion(&"sakuya")
	g._flood.set_level_at(placed_cell, 45.0)
	check("进入显式选舱态阻塞画框交互", g.arm_emergency_command("focus") and g._is_artwork_interaction_blocked())
	g._artwork_interaction._unhandled_input(click)
	check("武装选舱态点击画框不会触发赏画信号", _frame_clicks == 2)
	# 左键点击画框所在格同时作为选舱目标提交，不触发画框弹窗
	g._handle_command_input(click)
	check("选舱态左键提交分舱后自动退出武装态且不打开画框面板", not g.is_command_selection_armed() and not g._artwork_modal.is_open())
	# 重新武装后右键与 Esc 均干净退出
	g.cancel_command_selection()
	g.arm_emergency_command("focus")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	var right_handled: bool = g._handle_command_input(right)
	g.cancel_command_selection()
	g.arm_emergency_command("focus")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var esc_handled: bool = g._handle_command_input(esc)
	check("右键与 Esc（cancel_active_tool）均干净退出选舱态", right_handled and esc_handled and not g.is_command_selection_armed())
	await _test_armed_hud_buttons_and_power_draft(g)
	g.free()


func _on_spy_frame(_oid: int) -> void:
	_frame_clicks += 1


func _test_formal_and_live_snapshots() -> void:
	var g := _spawn(64001)
	g._cycle.day_index = 12
	g.voyage.voyage_mode = "endless"
	g.voyage.has_won_standard = true
	g._sync_voyage()
	g._weather.draw_forecast(12)
	g._weather.override_forecast_pair(StringName(IDS[2]), StringName(IDS[1]))
	g._hud._refresh_weather_label()
	var saved_ok: bool = g.session.save_formal()
	var slot: Dictionary = g.session.formal_slot()
	var snap_formal: Dictionary = slot.get("state", {}) as Dictionary
	check("白昼正式存档支持双卡复合预告写入", saved_ok and not snap_formal.is_empty())
	var g_load := _spawn(64002)
	var load_ok: bool = g_load.import_state(snap_formal)
	if not load_ok or g_load._weather.get_forecast_secondary_id() != StringName(IDS[1]):
		printerr("LOADDBG ok=", load_ok, " main=", g_load._weather.get_forecast_card_id(), " sec=", g_load._weather.get_forecast_secondary_id(), " slot_err=", slot.get("error"), " has_state=", slot.has("state"), " disk_w=", (slot.get("state", {}) as Dictionary).get("weather", {}))
	check("白昼正式存档双卡往返恢复主副卡", load_ok and g_load._weather.get_forecast_card_id() == StringName(IDS[2]) and g_load._weather.get_forecast_secondary_id() == StringName(IDS[1]) and g_load._weather.get_forecast_card_ids().size() == 2)

	# 夜间现场快照：先让巨浪真实瞬灌，再导出/导入，验证不重放瞬灌/瞬涌/周期
	var gn := _spawn(64003)
	gn._weather.override_forecast(StringName(IDS[1]))
	gn._cycle.force_next_phase()
	var wn: WeatherSystem = gn._weather
	for i: int in range(105):
		wn.tick(0.1) # t=10.5s，已过 10s 爆发与瞬灌
	var vol_before: float = gn._flood.get_ship_water_volume()
	var hazards_before: int = gn._hazards.get_active_count()
	var trig_before: Array = []
	for rt: Dictionary in wn.get_chip_runtimes():
		trig_before.append([float(rt.get("remaining_sec", 0.0)), int(rt.get("trigger_count", 0))])
	var rng_before: int = wn.get_weather_rng().state
	var live_snap: Dictionary = JSON.parse_string(JSON.stringify(gn.export_state()))
	gn.import_state(live_snap)
	var vol_after1: float = gn._flood.get_ship_water_volume()
	var rng_after1: int = gn._weather.get_weather_rng().state
	gn.import_state(live_snap)
	var vol_after2: float = gn._flood.get_ship_water_volume()
	var trig_after: Array = []
	for rt2: Dictionary in gn._weather.get_chip_runtimes():
		trig_after.append([float(rt2.get("remaining_sec", 0.0)), int(rt2.get("trigger_count", 0))])
	var hz_same: bool = gn._hazards.get_active_count() == hazards_before
	check("夜间现场快照往返/重复导入不重放瞬灌、不重抽周期且 RNG 与计时保持", hazards_before > 0 and vol_before > 0.0 and is_equal_approx(vol_before, vol_after1) and is_equal_approx(vol_before, vol_after2) and hz_same and rng_before == rng_after1 and trig_before.size() == trig_after.size() and trig_before.size() > 0 and is_equal_approx(float(trig_before[0][0]), float(trig_after[0][0])) and int(trig_before[0][1]) == int(trig_after[0][1]))
	gn.set_night_paused(true)
	var file_before_night: String = FileAccess.get_file_as_string(gn.formal_save_path) if FileAccess.file_exists(gn.formal_save_path) else ""
	var night_save_ok: bool = gn.session.save_formal()
	var file_after_night: String = FileAccess.get_file_as_string(gn.formal_save_path) if FileAccess.file_exists(gn.formal_save_path) else ""
	check("夜间暂停态正式存档仍禁止且不改盘文件", not night_save_ok and file_before_night == file_after_night)
	g.free()
	g_load.free()
	gn.free()

var _draft_pw_warnings: Array[Dictionary] = []


func _draft_pw_provider() -> Array[Dictionary]:
	return _draft_pw_warnings.duplicate(true)


func _click_event_at(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	return ev


func _test_armed_hud_buttons_and_power_draft(g: Node) -> void:
	g.set_night_paused(false)
	get_window().size = Vector2i(1280, 720)
	g._hud.refresh_command_bar()
	g._hud.call("_layout_command_bar")
	await get_tree().process_frame
	await get_tree().process_frame
	var hud = g._hud
	var focus_btn := hud.get("_command_focus_btn") as Button
	var power_btn := hud.get("_command_power_btn") as Button
	var pause_btn: Button = g.feedback.pause_button
	var ledger_btn: Button = g._ledger.get("_toggle_button") as Button
	var all_buttons := [focus_btn, power_btn, pause_btn, ledger_btn]
	var all_not_swallowed := true
	for b_var: Variant in all_buttons:
		var btn: Button = b_var as Button
		if btn == null or not btn.is_visible_in_tree() or btn.get_global_rect().size.x <= 0.0:
			all_not_swallowed = false
			continue
		var center := btn.get_global_rect().get_center()
		if not g.is_screen_point_over_gui(center) or bool(g._handle_command_input(_click_event_at(center, true))):
			all_not_swallowed = false
	check("武装选舱态不吞重点抢险/保电/暂停/倍速与账本等 HUD 按钮位置点击", all_not_swallowed)

	# 真实通过 Viewport.push_input 走 GUI 点击：点重点抢险按钮正常切换退出选舱；点暂停切换夜停；点账本展开
	g.cancel_command_selection()
	g.arm_emergency_command("focus")
	var f_center := focus_btn.get_global_rect().get_center()
	get_viewport().push_input(_click_event_at(f_center, true), true)
	get_viewport().push_input(_click_event_at(f_center, false), true)
	check("武装态真实 GUI 点击重点抢险按钮触发按钮自身回调", not g.is_command_selection_armed())

	var pause_before := bool(g.night_paused)
	var p_center := pause_btn.get_global_rect().get_center()
	get_viewport().push_input(_click_event_at(p_center, true), true)
	get_viewport().push_input(_click_event_at(p_center, false), true)
	check("武装/普通态 HUD 暂停按钮点击不被选舱吞掉", g.night_paused != pause_before or bool(g._handle_command_input(_click_event_at(p_center, true))) == false)
	if g.night_paused != pause_before and g.night_paused:
		g.set_night_paused(false)

	# 保电暂停草案：解析出电源分舱并具备 sea_command_overlay 高亮
	if bool(g.get_emergency_command_status().active) or float(g.get_emergency_command_status().cooldown_remaining) > 0.0:
		g.set_night_paused(false)
		g._crew.advance(19.0)
	g._weather.override_forecast(&"calm_swell")
	g._weather.activate_night(int(g._cycle.day_index))
	var src_p: Vector2i = g._flood.get_power_source_cells()[0]
	var pw_d: Dictionary = {
		"warning_id": "pw_draft_hud", "type": "power_surge", "visual": "surge", "persistent": false, "remaining_sec": 4.5,
		"target_cell": src_p, "compartment_id": g._flood.get_compartment_id_for_cell(src_p), "recommended_command": "power", "cells": [src_p],
	}
	_draft_pw_warnings = [pw_d]
	g._crew.set_command_external_warnings_provider(Callable(self, "_draft_pw_provider"))
	g.set_night_paused(true)
	var st_pw: Dictionary = g.request_emergency_command("power", null)
	var draft_st: Dictionary = g.get_emergency_command_status().draft
	var info_pw: Dictionary = g.get_command_highlight_info()
	var ov: Node = g.get_sea_command_overlay()
	var comp_pw: FloodSystem.Compartment = g._flood.get_compartment_by_id(int(info_pw.get("compartment_id", -1)))
	check("保电草案保存解析电源分舱 ID 并在覆盖层高亮有效分舱", bool(st_pw.get("ok", false)) and int(draft_st.get("compartment_id", -1)) == g._flood.get_compartment_id_for_cell(src_p) and bool(info_pw.get("draft", false)) and str(info_pw.get("kind", "")) == "power" and comp_pw != null and not comp_pw.cells.is_empty() and str(info_pw.get("label", "")).contains("保电") and ov != null)
	g.cancel_command_selection()
	g._crew.set_command_external_warnings_provider(Callable())
	_draft_pw_warnings.clear()
	g.set_night_paused(false)
