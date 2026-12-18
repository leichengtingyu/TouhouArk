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
var mvp := &""
var remaining := 0.0
var alarm := false
var high_water := false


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
	if host.is_event_modal_open() or host._navigation_blocked or host._cycle.phase != GameCycle.Phase.DAY:
		error.hide()


func toggle(key: Key) -> void:
	if not _night() or host.is_event_modal_open() or host._navigation_blocked:
		return
	if key == KEY_SPACE:
		host.set_night_paused(not host.night_paused)
	elif key == KEY_F:
		host.night_speed_mult = 2.0 if host.night_speed_mult == 1.0 else 1.0
		refresh_controls()


func export_stats() -> Dictionary:
	return {"repairs": repairs, "resets": resets, "bailed": bailed}


func restore_stats(stats: Dictionary) -> void:
	repairs = int(stats.get("repairs", host._hazards.get_repairs()))
	resets = int(stats.get("resets", 0))
	bailed = float(stats.get("bailed", 0))
	bonus = 0
	high_water = false
	alarm = false
	mvp = &""
	if banner != null:
		banner.hide()
	if error != null:
		error.hide()
	if barks != null:
		barks.reset()


func _phase(phase: int, previous: int) -> void:
	refresh_controls()
	if phase == GameCycle.Phase.NIGHT:
		repairs = 0
		resets = 0
		bonus = 0
		bailed = 0
		high_water = false
		mvp = &""
		if banner != null:
			banner.hide()
	if previous == GameCycle.Phase.NIGHT:
		if barks != null:
			barks.reset()
		AudioManager.play("dawn_bell")


func _preview(state: int, _cell: Vector2i, reason: StringName, detail: StringName) -> void:
	if error == null:
		return
	error.hide()
	if state == BuildController.PreviewState.OK or host._cycle.phase != GameCycle.Phase.DAY or host._controller.get_mode() == BuildController.BuildMode.NONE:
		return
	if state == BuildController.PreviewState.NO_SCRAP and reason != BuildController.REASON_NO_SPIRIT_JADE:
		reason = BuildController.REASON_NO_SCRAP
	error.text = host._hud._reason_text(reason, detail)
	error.reset_size()
	error.show()
	_position_error()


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


func _resolved(_kind: StringName, _cell: Vector2i, outcome: StringName) -> void:
	if _night() and outcome == HazardManager.OUTCOME_REPAIRED:
		repairs += 1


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


func warning(active: bool) -> void:
	if active and not alarm:
		AudioManager.play("capsize_alarm")
	alarm = active


func captain_bail(drop: float) -> void:
	if _night() and drop > 0:
		bailed += drop
		if barks != null:
			barks.say(host._crew.get_captain_id(), "bail", host._player)


func report() -> void:
	if banner == null or host._cycle.was_night_skipped or host.voyage.run_state != "running":
		return
	var crew: CrewSystem = host._crew
	var best := 0.0
	var captain := {"repairs_completed": repairs, "breakers_reset": resets, "water_bailed_pct": bailed}
	var contribution := captain
	mvp = &""
	for member in crew.get_companions():
		var stats := crew.get_night_contribution(member.card_id)
		var actions := int(stats.repairs_completed) + int(stats.breakers_reset)
		captain.repairs_completed -= int(stats.repairs_completed)
		captain.breakers_reset -= int(stats.breakers_reset)
		var score := actions + float(stats.water_bailed_pct) / 100.0
		if score > best:
			best = score
			mvp = member.card_id
			contribution = stats
	if captain.repairs_completed + captain.breakers_reset + bailed / 100.0 > best:
		contribution = captain
		mvp = crew.get_captain_id()
	var winner := str(crew.get_registry().get_card(mvp).get("name", mvp)) if mvp != &"" else "—"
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
