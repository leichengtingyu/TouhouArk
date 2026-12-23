extends Node
## 战术按钮与表现层使用正常帧时间。统计只接收当夜实际发生的动作。
var host: Node
var pause_button: Button
var speed_button: Button
## 延迟到 setup() 创建，避免未挂树实例析构时残留孤立 UI 节点。
var error: Label
var banner
var barks
var repairs := 0
var resets := 0
var bonus := 0
var bailed := 0.0
var bailed_vol := 0.0
var total_bailed_vol := 0.0
var mvp := &""
var remaining := 0.0
var alarm := false
var high_water := false
## 第 19 棒：可选累计履历（跨夜累计，随存档持久化；仅运行中夜航成功动作计数）。
var total_repairs := 0
var total_resets := 0
var total_bailed := 0.0
var total_leaks_repaired := 0
var total_windows_repaired := 0


func setup(game: Node) -> void:
	host = game
	error = Label.new()
	banner = preload("res://scenes/dawn_report.gd").new()
	barks = preload("res://scenes/crew_barks.gd").new()
	var hud: SandboxHud = host._hud
	pause_button = hud._make_button("暂停 [Space]")
	speed_button = hud._make_button("1x [F]")
	hud._row.add_child(pause_button)
	hud._row.add_child(speed_button)
	pause_button.pressed.connect(toggle.bind(KEY_SPACE))
	speed_button.pressed.connect(toggle.bind(KEY_F))
	for control: Control in [error, banner]:
		hud.add_child(control)
		hud.move_child(control, hud.get_event_modal().get_index())
		control.hide()
		control.focus_mode = Control.FOCUS_NONE
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(5)
		style.set_content_margin_all(6)
		style.bg_color = Color("ae2635ee") if control == error else Color("162940e6")
		control.add_theme_stylebox_override("normal", style)
		control.add_theme_color_override("font_color", Color.WHITE)
	error.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.setup()
	banner.pressed.connect(banner.hide)
	hud._main_button.pressed.connect(banner.hide)
	host._view.add_child(barks)
	host._player.water_bailed.connect(captain_bail)
	if host._player.has_signal("water_bailed_volume") and not host._player.is_connected("water_bailed_volume", captain_bail_volume):
		host._player.connect("water_bailed_volume", captain_bail_volume)
	barks.rng.seed = hash(str(host.run_seed) + "/barks")
	EventBus.build_preview_changed.connect(_preview)
	EventBus.placement_rejected.connect(_rejected)
	EventBus.structure_built.connect(_placed)
	EventBus.block_placed.connect(_placed)
	EventBus.block_removed.connect(func(_id, _cell, _oid): AudioManager.play("build_demolish"))
	EventBus.hazard_spawned.connect(_spawn)
	EventBus.hazard_resolved.connect(_resolved)
	EventBus.breaker_tripped.connect(_trip)
	EventBus.breaker_reset.connect(_reset)
	EventBus.event_modal_opened.connect(func(_id, _card): AudioManager.play("event_open"))
	EventBus.phase_changed.connect(_phase)
	refresh_controls()


func _night() -> bool:
	return host._cycle.phase == GameCycle.Phase.NIGHT and host.voyage.run_state == "running"


func refresh_controls() -> void:
	if host == null or pause_button == null or error == null:
		return
	pause_button.visible = _night()
	speed_button.visible = _night()
	host._hud._timer_toggle_button.visible = not _night()
	pause_button.text = "继续 [Space]" if host.night_paused else "暂停 [Space]"
	speed_button.text = "%dx [F]" % int(host.night_speed_mult)
	if host._hud.has_method("set_night_pause_stamp"):
		host._hud.set_night_pause_stamp(host.night_paused)
	if host._hud.has_method("set_summary_voyage_running"):
		host._hud.set_summary_voyage_running(host.voyage.run_state == "running")
	if host._hud.has_method("refresh_summary_bar"):
		host._hud.refresh_summary_bar()
	if host.is_event_modal_open() or host._navigation_blocked or host._cycle.phase != GameCycle.Phase.DAY:
		error.hide()
	if hud_ok():
		host._hud.refresh_command_bar()


func hud_ok() -> bool:
	return host != null and host.get("_hud") != null


func toggle(key: Key) -> void:
	if not _night() or host.is_event_modal_open() or host._navigation_blocked:
		return
	if key == KEY_SPACE:
		host.set_night_paused(not host.night_paused)
	elif key == KEY_F:
		host.night_speed_mult = 2.0 if host.night_speed_mult == 1.0 else 1.0
		refresh_controls()


func export_stats() -> Dictionary:
	return {"repairs": repairs, "resets": resets, "bailed": bailed,
		"bailed_vol": bailed_vol, "total_bailed_vol": total_bailed_vol,
		"total_repairs": total_repairs, "total_resets": total_resets, "total_bailed": total_bailed,
		"total_leaks_repaired": total_leaks_repaired, "total_windows_repaired": total_windows_repaired}


func restore_stats(stats: Dictionary) -> void:
	repairs = int(stats.get("repairs", host._hazards.get_repairs()))
	resets = int(stats.get("resets", 0))
	bailed = float(stats.get("bailed", 0))
	bailed_vol = maxf(0.0, float(stats.get("bailed_vol", 0.0)))
	total_bailed_vol = maxf(0.0, float(stats.get("total_bailed_vol", 0.0)))
	bonus = 0
	high_water = false
	alarm = false
	mvp = &""
	# 第 19 棒：累计履历容错读入（旧档缺省回退 voyage 已导入值，再回退 0），并回写统一真源。
	var voyage: Variant = host.get("voyage") if host != null else null
	var has_totals: bool = stats.has("total_leaks_repaired") or stats.has("total_windows_repaired") \
		or stats.has("total_manual_breaker_resets") or stats.has("total_resets")
	if has_totals:
		total_repairs = maxi(int(stats.get("total_repairs", 0)), 0)
		total_resets = maxi(int(stats.get("total_resets", 0)), 0)
		total_bailed = maxf(float(stats.get("total_bailed", 0.0)), 0.0)
		total_leaks_repaired = maxi(int(stats.get("total_leaks_repaired", 0)), 0)
		total_windows_repaired = maxi(int(stats.get("total_windows_repaired", 0)), 0)
	elif voyage != null:
		total_leaks_repaired = maxi(int(voyage.get("leaks_repaired")), 0)
		total_windows_repaired = maxi(int(voyage.get("windows_repaired")), 0)
		total_resets = maxi(int(voyage.get("manual_breaker_resets")), 0)
		total_repairs = total_leaks_repaired + total_windows_repaired
		total_bailed = 0.0
	else:
		total_repairs = 0
		total_resets = 0
		total_bailed = 0.0
		total_leaks_repaired = 0
		total_windows_repaired = 0
	_sync_history_to_voyage()
	if banner != null:
		banner.hide()
	if error != null:
		error.hide()
	if barks != null:
		barks.reset()


## 累计履历同步到 voyage 统一真源（供胜利结算卷轴「航行履历」与存档读取）。
func _sync_history_to_voyage() -> void:
	if host == null:
		return
	var voyage: Variant = host.get("voyage")
	if voyage == null:
		return
	# 兼容单测桩（FakeVoyage 等未声明履历字段的对象）：仅回写真实存在的属性，避免脚本报错。
	if voyage.get("leaks_repaired") != null:
		voyage.set("leaks_repaired", total_leaks_repaired)
	if voyage.get("windows_repaired") != null:
		voyage.set("windows_repaired", total_windows_repaired)
	if voyage.get("manual_breaker_resets") != null:
		voyage.set("manual_breaker_resets", total_resets)


func _phase(phase: int, previous: int) -> void:
	refresh_controls()
	if phase == GameCycle.Phase.NIGHT:
		repairs = 0
		resets = 0
		bonus = 0
		bailed = 0
		bailed_vol = 0.0
		high_water = false
		mvp = &""
		if banner != null:
			banner.hide()
	if previous == GameCycle.Phase.NIGHT:
		if barks != null:
			barks.reset()
		AudioManager.play("dawn_bell")


func _preview(state: int, cell: Vector2i, reason: StringName, detail: StringName) -> void:
	if error == null:
		return
	error.hide()
	if state == BuildController.PreviewState.OK or host._cycle.phase != GameCycle.Phase.DAY or host._controller.get_mode() == BuildController.BuildMode.NONE:
		return
	if state == BuildController.PreviewState.NO_SCRAP and reason != BuildController.REASON_NO_SPIRIT_JADE:
		reason = BuildController.REASON_NO_SCRAP
	if reason == BuildController.REASON_NO_SCRAP and reason != BuildController.REASON_NO_SPIRIT_JADE:
		error.text = build_scrap_shortfall_text(cell)
	else:
		error.text = host._hud._reason_text(reason, detail)
	error.reset_size()
	error.show()
	_position_error()


func build_scrap_shortfall_text(cell: Vector2i) -> String:
	if host == null or host._controller == null or host._ops == null:
		return "废料不足"
	var ctl: BuildController = host._controller as BuildController
	var quote: int = ctl.get_mode_cost_quote(cell)
	var surcharge: int = _mode_width_surcharge_raw(cell)
	if surcharge > 0:
		return "废料不足（需 %d，含超宽加成）" % quote
	return "废料不足（需 %d）" % quote


func _mode_width_surcharge_raw(cell: Vector2i) -> int:
	var ctl: BuildController = host._controller as BuildController
	var ops: M2DeckOps = host._ops as M2DeckOps
	if ctl == null or ops == null:
		return 0
	match ctl.get_mode():
		BuildController.BuildMode.EXPAND_DECK:
			return maxi(0, ops.get_cost_expand(cell.x) - ops.get_cost_expand(-1))
		BuildController.BuildMode.BUILD_UPPER:
			var deck: M2DeckOps.DeckInfo = ops.get_deck_at_row(cell.y)
			var cur: int = ops.get_cost_upper(deck.index if deck != null else -1, cell.x)
			return maxi(0, cur - ops.get_cost_upper(-1, -1))
	return 0


func _position_error() -> void:
	if error == null:
		return
	var vp := get_viewport()
	error.position = (vp.get_mouse_position() + Vector2(17, 21)).clamp(Vector2.ZERO, vp.get_visible_rect().size - error.size)


func _rejected(reason: StringName, cell: Vector2i, _size: Vector2i) -> void:
	_preview(BuildController.PreviewState.BAD, cell, reason, &"")


func _placed(_id := &"", _cell := Vector2i.ZERO, _oid := 0) -> void:
	AudioManager.play("build_place")


func _spawn(kind: StringName, _cell: Vector2i) -> void:
	if kind == FloodSystem.LEAK_KIND:
		AudioManager.play("hazard_leak")


func _resolved(kind: StringName, _cell: Vector2i, outcome: StringName) -> void:
	if _night() and outcome == HazardManager.OUTCOME_REPAIRED:
		repairs += 1
		total_repairs += 1
		if kind == FloodSystem.LEAK_KIND:
			total_leaks_repaired += 1
		elif kind == FloodSystem.WINDOW_KIND:
			total_windows_repaired += 1
		_sync_history_to_voyage()


func _trip() -> void:
	AudioManager.play("power_trip")
	if _night() and barks != null:
		barks.say(host._crew.get_captain_id(), "power_trip", host._player)


func _reset() -> void:
	AudioManager.play("power_reset")
	# 每日自动复位不属于船长大人的复电贡献，不计入昨夜战报复电数。
	var flood: FloodSystem = host.get("_flood") as FloodSystem if host != null else null
	if flood != null and flood.was_last_breaker_reset_auto():
		return
	if _night():
		resets += 1
		total_resets += 1
		_sync_history_to_voyage()


func warning(active: bool) -> void:
	if active and not alarm:
		AudioManager.play("capsize_alarm")
	alarm = active


func captain_bail(drop: float) -> void:
	if _night() and drop > 0:
		bailed += drop
		total_bailed += drop
		_sync_history_to_voyage()
		if barks != null:
			barks.say(host._crew.get_captain_id(), "bail", host._player)


func captain_bail_volume(drained_vol: float, _mult: float = 1.0) -> void:
	if _night() and drained_vol > 0.0:
		bailed_vol += drained_vol
		total_bailed_vol += drained_vol


## 全航程全船累计舀水排出（船长 + 全部同伴，真实格数）：船长累计由本节点持久化，同伴累计由 CrewSystem 持久化。
func get_ship_total_bailed_vol() -> float:
	var crew_total := 0.0
	if host != null:
		var crew: Variant = host.get("_crew")
		if crew != null and crew.has_method("get_total_bail_vol_run"):
			crew_total = float(crew.call("get_total_bail_vol_run"))
	return total_bailed_vol + crew_total


## 终夜功勋（只读辅助）：沿用既有 MVP 评分与同分规则，不受 run_state != "running" 拦截，
## 供黎明战报与胜利卷轴共用。无有效贡献时 mvp_id 为空、has_merit=false（展示「昨夜平静」）。
func compute_night_merit() -> Dictionary:
	var empty := {"mvp_id": &"", "mvp_name": "", "score": 0.0, "contribution": {}, "has_merit": false, "captain": {}}
	if host == null or host.get("_crew") == null:
		return empty
	var crew: CrewSystem = host._crew
	var best := 0.0
	var captain := {"repairs_completed": repairs, "breakers_reset": resets, "water_bailed_pct": bailed, "water_bailed_vol": bailed_vol}
	var contribution: Dictionary = captain.duplicate(true)
	var mvp_id: StringName = &""
	for member in crew.get_companions():
		var stats := crew.get_night_contribution(member.card_id)
		var actions := int(stats.repairs_completed) + int(stats.breakers_reset)
		captain.repairs_completed -= int(stats.repairs_completed)
		captain.breakers_reset -= int(stats.breakers_reset)
		var score := actions + float(stats.water_bailed_pct) / 100.0
		if score > best:
			best = score
			mvp_id = member.card_id
			contribution = stats
	var captain_score := float(captain.repairs_completed + captain.breakers_reset) + bailed / 100.0
	if captain_score > best:
		contribution = captain
		mvp_id = crew.get_captain_id()
		best = captain_score
	var mvp_name := ""
	var has_merit: bool = mvp_id != &"" and best > 0.0
	if mvp_id != &"":
		mvp_name = str(crew.get_registry().get_card(mvp_id).get("name", mvp_id))
	return {"mvp_id": mvp_id, "mvp_name": mvp_name if has_merit else "", "score": best,
		"contribution": contribution, "has_merit": has_merit, "captain": captain}


func report() -> void:
	if banner == null or host._cycle.was_night_skipped or host.voyage.run_state != "running":
		return
	var crew: CrewSystem = host._crew
	var merit: Dictionary = compute_night_merit()
	mvp = merit.get("mvp_id", &"") as StringName
	var contribution: Dictionary = merit.get("contribution", {}) as Dictionary
	var winner := str(merit.get("mvp_name", "")) if mvp != &"" else ""
	if winner.is_empty():
		winner = "—"
	var damage := "船体受损" if host.voyage.night_damaged else "无伤 · 奉纳玉 +%d" % bonus
	banner.text = "昨夜战报   修补清障 %d   复电 %d   %s   MVP %s    ×" % [repairs, resets, damage, winner]
	banner.populate(host, self, winner, contribution)
	banner.reset_size()
	banner.modulate.a = 1
	remaining = 6.0
	banner.show()
	_layout_report()


func _layout_report() -> void:
	if banner == null or host == null:
		return
	var hud: SandboxHud = host._hud
	var right := get_viewport().get_visible_rect().end.x
	var panel: Control = host.debug_panel
	if panel != null and panel.visible:
		right = minf(right, panel.get_global_rect().position.x)
	var bottom := SandboxHud.get_total_height()
	if hud.is_alert_visible():
		bottom = maxf(bottom, hud._alert_label.get_global_rect().end.y)
	var left := hud.get_weather_label_rect().end.x if hud.is_weather_label_visible() else 0.0
	if right - left < banner.size.x + 20.0:
		bottom = maxf(bottom, hud.get_weather_label_rect().end.y)
		left = 0.0
	banner.position = Vector2((left + right - banner.size.x) * 0.5, bottom + 10.0)


func _process(delta: float) -> void:
	if error == null or banner == null or barks == null or host == null:
		return
	if error.visible:
		# GUI 截获悬停时不把下方甲板的错误带到按钮上。
		error.modulate.a = 1.0 if get_viewport().gui_get_hovered_control() == null else 0.0
		_position_error()
	if banner.visible:
		if host._cycle.phase == GameCycle.Phase.DAY:
			remaining = minf(remaining, 0.35)
		remaining -= delta
		_layout_report()
		banner.modulate.a = clampf(remaining / 0.6, 0, 1)
		if remaining <= 0:
			banner.hide()
	if not _night() or host.night_paused or host.is_event_modal_open():
		return
	var flood: FloodSystem = host._flood
	var crew: CrewSystem = host._crew
	var heavy := flood.get_max_level() >= 70.0
	if heavy and not high_water:
		barks.say(crew.get_captain_id(), "heavy_flood", host._player)
	high_water = heavy
	if barks.global_wait > 0:
		return
	for member in crew.get_companions():
		if member.action in [CrewSystem.ACTION_BAIL, CrewSystem.ACTION_REPAIR]:
			if barks.say(member.card_id, String(member.action), host.get_companion_actor(member.card_id)):
				return
