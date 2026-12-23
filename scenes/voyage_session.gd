extends Node
## Coordinates the formal slot, launch flow and navigation for one sandbox.

const SaveManager = preload("res://core/save_manager.gd")

var _host: Node
var _navigation: CanvasLayer
var _save_manager: SaveManager
var _launch_pending := false
var _has_run := false
var debug_jumping := false


func setup(host: Node, interactive: bool) -> void:
	_host = host
	if interactive and host.formal_save_path.is_empty():
		host.formal_save_path = SaveManager.DEFAULT_PATH
	if not host.formal_save_path.is_empty():
		_save_manager = SaveManager.new(host.formal_save_path)
		EventBus.day_started.connect(_on_save_dawn)
	if interactive or host.show_navigation:
		_navigation = preload("res://scenes/navigation_overlay.gd").new()
		add_child(_navigation)
		_navigation.setup(host)
		if host.launch_seed == null:
			_navigation.show_cover()
	_has_run = host.launch_seed != null or _navigation == null
	if _save_manager != null and _has_run:
		_autosave()


func has_navigation() -> bool:
	return _navigation != null


func is_navigation_open() -> bool:
	return _navigation != null and _navigation.is_open()


func _on_save_dawn(day: int) -> void:
	if day > 1 and not debug_jumping and _save_manager != null:
		_autosave()


func _autosave() -> void:
	var saved := _write_formal_save()
	_host._hud.show_day_action_feedback("黎明已自动存档" if saved else "黎明自动存档失败", saved)


func can_manage_formal_save() -> bool:
	return (_save_manager != null and _has_run and _host.voyage.run_state == "running"
		and _host._cycle.phase == GameCycle.Phase.DAY and not _host.is_event_modal_open())


func _write_formal_save() -> bool:
	return (_save_manager != null and _has_run and _host.voyage.run_state == "running"
		and _host._cycle.phase == GameCycle.Phase.DAY and _save_manager.write(_host.export_state()) == OK)


func save_formal() -> bool:
	if not can_manage_formal_save():
		return false
	var saved := _write_formal_save()
	_host._hud.show_day_action_feedback("航行已保存" if saved else "存档写入失败", saved)
	return saved


func formal_slot() -> Dictionary:
	return _save_manager.read() if _save_manager != null else {"error": ERR_FILE_NOT_FOUND}


func load_formal() -> bool:
	if not can_manage_formal_save():
		return false
	return _restore_formal_slot(formal_slot())


func continue_from_title() -> bool:
	if _navigation == null or not _navigation.is_title():
		return false
	return _restore_formal_slot(formal_slot())


func _restore_formal_slot(slot: Dictionary) -> bool:
	# 第 20 棒：读档前先收起派遣条（避免旧面板残留）。
	if _host.has_method("close_crew_dispatch_if_open"):
		_host.call("close_crew_dispatch_if_open")
	if slot.error != OK or not _host.import_state(slot.state):
		return false
	_has_run = true
	_host._controller.cancel_tool()
	if _host.debug_panel != null:
		_host.debug_panel.toggle_tool(_host.debug_panel.Tool.NONE)
		_host.debug_panel.refresh_catalogs()
	if _navigation != null:
		_navigation.close_overlay()
	_host._hud.show_day_action_feedback("已恢复白昼存档")
	return true


func retry_slot() -> Dictionary:
	if _host.voyage.run_state != "game_over":
		return {"error": ERR_UNAVAILABLE}
	var slot := formal_slot()
	if slot.error == OK:
		var saved_captain: StringName = StringName(slot.state.crew.get("captain_id", ""))
		if not _host._crew.get_registry().has_card(saved_captain):
			saved_captain = _host._crew.get_default_captain_card().get("id", &"")
		var saved_difficulty: String = Difficulty.normalize_id(
			str(slot.meta.get("difficulty_id", slot.state.get("difficulty_id", "normal"))))
		if (slot.meta.run_seed != str(_host.run_seed) or slot.meta.day != _host._cycle.day_index
			or saved_captain != _host._crew.get_captain_id()
			or saved_difficulty != _host.voyage.difficulty_id):
			return {"error": ERR_UNAVAILABLE}
	return slot


func retry_day() -> bool:
	return _restore_formal_slot(retry_slot())


func return_to_title() -> void:
	if _navigation != null:
		_navigation.show_cover()


## 第 19 棒：胜利结算卷轴「名作图鉴」入口——只打开导航层的永久图鉴，不改动 run_state。
func open_gallery() -> bool:
	if _navigation == null:
		return false
	_navigation.show_gallery()
	return true


func make_new_voyage(mode: String, seed_override: Variant = null, captain_id: StringName = &"",
		difficulty_id: String = "") -> Node:
	var scene: PackedScene = load(_host.scene_file_path)
	var next = scene.instantiate()
	next.voyage.config = _host.voyage.config.duplicate(true)
	next.voyage.voyage_mode = mode
	next.launch_difficulty_id = Difficulty.normalize_id(
		difficulty_id if difficulty_id.strip_edges() != "" else _host.voyage.difficulty_id)
	next.crew_registry_override = _host.crew_registry_override
	next.launch_captain_id = captain_id if captain_id != &"" else _host._crew.get_captain_id()
	next.formal_save_path = _host.formal_save_path
	# 注入隔离图鉴路径时，新航程须继承同一路径（测试隔离与自定义存储）。
	next.artwork_gallery_path = _host.artwork_gallery_path
	next.guest_chronicle_path = _host.guest_chronicle_path
	next.show_navigation = _host.show_navigation
	next.launch_seed = _fresh_seed() if seed_override == null else int(seed_override)
	return next


func start_new_voyage(mode: String, seed_override: Variant = null, captain_id: StringName = &"",
		difficulty_id: String = "") -> void:
	if _launch_pending or not _host.voyage.config.modes.has(mode):
		return
	_launch_pending = true
	_replace_voyage.call_deferred(mode, seed_override, captain_id, difficulty_id)


func _replace_voyage(mode: String, seed_override: Variant, captain_id: StringName, difficulty_id: String = "") -> void:
	var next := make_new_voyage(mode, seed_override, captain_id, difficulty_id)
	if _host.get_tree().change_scene_to_node(next) != OK:
		next.free()
		_launch_pending = false
		if _navigation != null:
			_navigation.show_launch_error()


func restart_with_seed(seed_override: int) -> void:
	if _navigation != null:
		_navigation.request_new(_host.voyage.voyage_mode, seed_override, _host._crew.get_captain_id(),
			_host.voyage.difficulty_id)
	else:
		start_new_voyage(_host.voyage.voyage_mode, seed_override, _host._crew.get_captain_id(),
			_host.voyage.difficulty_id)


func restart_voyage() -> void:
	if _navigation != null:
		_navigation.request_new(_host.voyage.voyage_mode, null, _host._crew.get_captain_id(),
			_host.voyage.difficulty_id)
	else:
		start_new_voyage(_host.voyage.voyage_mode, null, _host._crew.get_captain_id(),
			_host.voyage.difficulty_id)


func _fresh_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# PCG exposes 32 bits per draw. Both halves form one signed 64-bit seed.
	var seed := (rng.randi() << 32) | rng.randi()
	while seed == _host.run_seed:
		seed = (rng.randi() << 32) | rng.randi()
	return seed
