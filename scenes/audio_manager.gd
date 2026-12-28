extends Node
## 全局音效与用户偏好设置管理器（Autoload：AudioManager）。
## 统一持久化音效档位与无边框全屏显示模式至 user://settings.cfg（测试可注入隔离路径）。

signal display_mode_changed(is_fullscreen: bool)
signal bgm_volume_changed(percent: int)

const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_WINDOWED_SIZE := Vector2i(1280, 720)
const DEFAULT_BGM_VOLUME_PERCENT: int = 80

var sounds: Dictionary = ConfigLoader.load_dict("res://data/sfx_manifest.json").sounds
var players := {}
var last_play := {}
var level := 3
var bgm_volume_percent: int = DEFAULT_BGM_VOLUME_PERCENT
const ARTWORK_SHOWCASE_MODES := ["all", "new_only", "off"]
var artwork_showcase_mode: String = "all"
var fullscreen := false
var settings_path: String = SETTINGS_PATH
var _windowed_size: Vector2i = DEFAULT_WINDOWED_SIZE
var _windowed_pos: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings("", false)
	if is_headless():
		return
	for id: String in sounds:
		var player := AudioStreamPlayer.new()
		player.stream = load(sounds[id].path)
		add_child(player)
		players[id] = player
	set_level(level, false)
	if fullscreen:
		set_fullscreen(true, false)


func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func set_level(value: int, persist: bool = true) -> void:
	level = clampi(value, 0, 4)
	for id: String in players:
		if level == 0:
			players[id].stop()
		else:
			players[id].volume_db = float(sounds[id].volume_db) + linear_to_db(level / 4.0)
	if persist:
		save_settings()


## 背景音乐音量（0–100，独立于音效档位）。持久化到 settings.cfg 的 [audio] bgm_volume。
func set_bgm_volume_percent(value: int, persist: bool = true) -> void:
	var clamped: int = clampi(value, 0, 100)
	bgm_volume_percent = clamped
	bgm_volume_changed.emit(bgm_volume_percent)
	if persist:
		save_settings()


## 线性音量（0.0–1.0），供 BgmManager 与设置滑条换算。
func get_bgm_volume_linear() -> float:
	return float(bgm_volume_percent) / 100.0


## 线性音量换算分贝：0 → -80dB 静音底线，其余 linear_to_db。
static func bgm_linear_to_db(linear: float) -> float:
	var v: float = clampf(linear, 0.0, 1.0)
	if v <= 0.0001:
		return -80.0
	return linear_to_db(v)


func get_bgm_volume_db() -> float:
	return bgm_linear_to_db(get_bgm_volume_linear())


func set_fullscreen(enabled: bool, persist: bool = true) -> void:
	fullscreen = enabled
	if not is_headless():
		if enabled:
			if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
				var cur_size: Vector2i = DisplayServer.window_get_size()
				if cur_size.x > 0 and cur_size.y > 0:
					_windowed_size = cur_size
				_windowed_pos = DisplayServer.window_get_position()
			# 统一使用无边框全屏（严禁 WINDOW_MODE_EXCLUSIVE_FULLSCREEN）。
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var target_size: Vector2i = _windowed_size if (_windowed_size.x > 0 and _windowed_size.y > 0) else DEFAULT_WINDOWED_SIZE
			DisplayServer.window_set_size(target_size)
			var screen_idx: int = DisplayServer.window_get_current_screen()
			var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen_idx)
			if usable.size.x > 0 and usable.size.y > 0:
				var centered := usable.position + (usable.size - target_size) / 2
				centered.x = maxi(centered.x, usable.position.x)
				centered.y = maxi(centered.y, usable.position.y)
				DisplayServer.window_set_position(centered)
	if persist:
		save_settings()
	display_mode_changed.emit(fullscreen)


func toggle_fullscreen(persist: bool = true) -> bool:
	set_fullscreen(not fullscreen, persist)
	return fullscreen


func get_saved_windowed_size() -> Vector2i:
	return _windowed_size


func set_artwork_showcase_mode(mode: String, persist: bool = true) -> void:
	artwork_showcase_mode = mode if ARTWORK_SHOWCASE_MODES.has(mode) else "all"
	if persist:
		save_settings()


func save_settings(path: String = "") -> int:
	var target: String = path if not path.is_empty() else settings_path
	if target.is_empty():
		return ERR_INVALID_PARAMETER
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "level", level)
	cfg.set_value("audio", "bgm_volume", bgm_volume_percent)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "artwork_showcase_mode", artwork_showcase_mode)
	cfg.set_value("display", "windowed_width", _windowed_size.x)
	cfg.set_value("display", "windowed_height", _windowed_size.y)
	return cfg.save(target)


func load_settings(path: String = "", apply_display: bool = true) -> int:
	var target: String = path if not path.is_empty() else settings_path
	if target.is_empty() or not FileAccess.file_exists(target):
		return ERR_FILE_NOT_FOUND
	var cfg := ConfigFile.new()
	var err: int = cfg.load(target)
	if err != OK:
		return err
	level = clampi(int(cfg.get_value("audio", "level", level)), 0, 4)
	bgm_volume_percent = clampi(int(cfg.get_value("audio", "bgm_volume", bgm_volume_percent)), 0, 100)
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	set_artwork_showcase_mode(str(cfg.get_value("display", "artwork_showcase_mode", "all")), false)
	var w: int = int(cfg.get_value("display", "windowed_width", DEFAULT_WINDOWED_SIZE.x))
	var h: int = int(cfg.get_value("display", "windowed_height", DEFAULT_WINDOWED_SIZE.y))
	if w > 0 and h > 0:
		_windowed_size = Vector2i(w, h)
	set_level(level, false)
	bgm_volume_changed.emit(bgm_volume_percent)
	if apply_display:
		set_fullscreen(fullscreen, false)
	return OK


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return
	var is_f11: bool = key_ev.keycode == KEY_F11
	var is_alt_enter: bool = (key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER) and key_ev.alt_pressed
	if is_f11 or is_alt_enter:
		toggle_fullscreen(true)
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func play(id: String) -> bool:
	if level == 0 or not sounds.has(id):
		return false
	var now := Time.get_ticks_msec()
	if last_play.has(id) and now - int(last_play[id]) < int(sounds[id].min_interval_ms):
		return false
	last_play[id] = now
	if players.has(id):
		players[id].play()
	return true
