extends Node
## BGM 零报错热插拔管理器（Autoload 单例名：BgmManager）。
##
## 约定：
## - 资源目录 res://assets/audio/bgm/，4 个逻辑槽位：title / day / night / victory。
## - 每个槽位按 ogg → mp3 → wav 优先级探测同名资源（ResourceLoader.exists + list_directory，PCK 兼容）。
## - 目录为空或某槽位缺曲目时静默跳过：不播、不报错、不 push_error/push_warning。
## - 切换槽位使用约 1.0s 音量淡入淡出（Crossfade）；同槽位/同曲目重复请求不重头截断。
## - 音量统一读取 AudioManager.bgm_volume_percent（0–100），0% 时输出 -80dB 静默。

signal slot_changed(slot: StringName)
signal track_started(slot: StringName, stream_path: String)

const BGM_DIR: String = "res://assets/audio/bgm"
const SLOTS: Array[StringName] = [&"title", &"day", &"night", &"victory"]
const EXTENSIONS: Array[String] = ["ogg", "mp3", "wav"]
const CROSSFADE_SECONDS: float = 1.0
const SILENCE_DB: float = -80.0

var crossfade_seconds: float = CROSSFADE_SECONDS
var _current_slot: StringName = &""
var _current_path: String = ""
var _players: Array[AudioStreamPlayer] = []
var _active_index: int = -1
var _active_elapsed: float = 0.0
var _active_fade_duration: float = 0.0
var _fading: Array[Dictionary] = []
## 无头（CI/自检）模式下不向音频服务器提交播放实例，仅维护逻辑播放/淡入状态，避免测试进程退出时残留 AudioStreamPlayback。
var _headless_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	if is_instance_valid(AudioManager) and not AudioManager.bgm_volume_changed.is_connected(_on_bgm_volume_changed):
		AudioManager.bgm_volume_changed.connect(_on_bgm_volume_changed)


func _exit_tree() -> void:
	# 退出时立即停止并释放音频播放器与音频流，避免音频服务器残留播放实例导致退出泄漏告警。
	stop_all()
	for player: AudioStreamPlayer in _players:
		if player != null and is_instance_valid(player):
			player.stream = null
			player.free()
	_players.clear()
	if is_instance_valid(AudioManager) and AudioManager.bgm_volume_changed.is_connected(_on_bgm_volume_changed):
		AudioManager.bgm_volume_changed.disconnect(_on_bgm_volume_changed)


func _on_bgm_volume_changed(_percent: int) -> void:
	# 每帧淡入/播放态会读取最新音量；此处主动刷新一次使静音立即生效。
	if _active_index >= 0 and _active_index < _players.size():
		var player: AudioStreamPlayer = _players[_active_index]
		if player != null and is_instance_valid(player) and _active_fade_duration <= 0.0:
			player.volume_db = _target_db()


## 纯函数：线性音量（0..1）换算为分贝；0 返回 -80dB 作为静音底线（避免 -inf 异常）。
static func linear_to_bgm_db(linear: float) -> float:
	var v: float = clampf(linear, 0.0, 1.0)
	if v <= 0.0001:
		return SILENCE_DB
	return linear_to_db(v)


func _volume_linear() -> float:
	if is_instance_valid(AudioManager):
		return AudioManager.get_bgm_volume_linear()
	return 1.0


func _target_db() -> float:
	return linear_to_bgm_db(_volume_linear())


func get_effective_volume_db() -> float:
	return _target_db()


## 获取某槽位应播放的资源路径；不存在返回空串（静默）。按 ogg → mp3 → wav 优先级。
func resolve_slot_path(slot: StringName) -> String:
	if not SLOTS.has(slot):
		return ""
	var base: String = "%s/%s" % [BGM_DIR, String(slot)]
	for ext: String in EXTENSIONS:
		var candidate: String = "%s.%s" % [base, ext]
		if ResourceLoader.exists(candidate):
			return candidate
	# PCK 兼容回退：优先 ResourceLoader.list_directory，失败静默回退 DirAccess；不做任何告警。
	var entries: Array[String] = _list_bgm_entries()
	var best_rank: int = EXTENSIONS.size()
	var best_name: String = ""
	var want: String = String(slot).to_lower()
	for entry_name: String in entries:
		var file_name: String = entry_name.get_file()
		var lower: String = file_name.to_lower()
		for i: int in range(EXTENSIONS.size()):
			if lower == "%s.%s" % [want, EXTENSIONS[i]] and i < best_rank:
				best_rank = i
				best_name = file_name
	if best_name == "":
		return ""
	var listed_path: String = "%s/%s" % [BGM_DIR, best_name]
	if ResourceLoader.exists(listed_path):
		return listed_path
	return ""


func _list_bgm_entries() -> Array[String]:
	var out: Array[String] = []
	var raw_names: Array[String] = []
	var got_listing: bool = false
	if ResourceLoader.has_method("list_directory"):
		var listed: Variant = ResourceLoader.call("list_directory", BGM_DIR)
		if listed is PackedStringArray:
			got_listing = true
			for item: String in (listed as PackedStringArray):
				raw_names.append(item)
		elif listed is Array:
			got_listing = true
			for item: Variant in (listed as Array):
				raw_names.append(str(item))
	if not got_listing:
		var dir: DirAccess = DirAccess.open(BGM_DIR)
		if dir != null:
			dir.list_dir_begin()
			var name: String = dir.get_next()
			while name != "":
				if not dir.current_is_dir() and not name.begins_with("."):
					raw_names.append(name)
				name = dir.get_next()
			dir.list_dir_end()
	for item_text: String in raw_names:
		var text: String = item_text.strip_edges()
		if text == "" or text.begins_with("."):
			continue
		var normalized: String = text.get_file()
		if normalized.ends_with(".import"):
			normalized = normalized.trim_suffix(".import")
		if normalized.ends_with(".remap"):
			normalized = normalized.trim_suffix(".remap")
		if normalized == "" or normalized.begins_with(".") or out.has(normalized):
			continue
		var lower: String = normalized.to_lower()
		var ext: String = lower.get_extension()
		if not EXTENSIONS.has(ext):
			continue
		out.append(normalized)
	return out


func get_current_slot() -> StringName:
	return _current_slot


func get_current_path() -> String:
	return _current_path


func is_active_playing() -> bool:
	if _active_index < 0 or _active_index >= _players.size():
		return false
	var player: AudioStreamPlayer = _players[_active_index]
	if DisplayServer.get_name() == "headless":
		return _headless_active and player != null and is_instance_valid(player)
	return player != null and is_instance_valid(player) and player.playing


func get_active_volume_db() -> float:
	if not is_active_playing():
		return _target_db()
	return _players[_active_index].volume_db


## 切换逻辑槽位。无对应曲目时静默淡出当前曲目并返回 false；同槽位同曲不重头截断。
func play_slot(slot: StringName) -> bool:
	if not SLOTS.has(slot):
		return false
	var path: String = resolve_slot_path(slot)
	if slot == _current_slot and path == _current_path:
		if path == "":
			return false
		return is_active_playing()
	if path != "" and path == _current_path and is_active_playing():
		# 不同槽位指向同一曲目：不重头截断。
		_current_slot = slot
		slot_changed.emit(slot)
		return true
	# 淡出当前曲目。
	_begin_fade_out_active()
	_current_slot = slot
	_current_path = path
	slot_changed.emit(slot)
	if path == "":
		return false
	var stream: Resource = load(path)
	if not (stream is AudioStream):
		_current_path = ""
		return false
	var audio_stream: AudioStream = stream as AudioStream
	_configure_loop(audio_stream)
	var player: AudioStreamPlayer = _acquire_player()
	player.stream = audio_stream
	player.volume_db = SILENCE_DB
	if DisplayServer.get_name() == "headless":
		_headless_active = true
	else:
		player.play()
	_active_index = _players.find(player)
	_active_elapsed = 0.0
	_active_fade_duration = maxf(crossfade_seconds, 0.0)
	if _active_fade_duration <= 0.0:
		player.volume_db = _target_db()
	track_started.emit(slot, path)
	return true


func _configure_loop(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var frames: int = int(round(wav.get_length() * float(maxi(wav.mix_rate, 1))))
		wav.loop_end = maxi(frames, 1)
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	# 运行时兜底：即使导入资源漏勾 loop，也强制开启循环，避免播完静音。
	if "loop" in stream:
		stream.set("loop", true)


func _acquire_player() -> AudioStreamPlayer:
	# 优先复用空闲/淡出中的播放器，其次新建（通常最多 2~3 个）。
	for i: int in range(_players.size()):
		if i == _active_index:
			continue
		var busy: bool = false
		for entry: Dictionary in _fading:
			if int(entry.get("index", -1)) == i:
				busy = true
				break
		if not busy:
			return _players[i]
	for entry: Dictionary in _fading:
		var idx: int = int(entry.get("index", -1))
		if idx >= 0 and idx < _players.size():
			var reused: AudioStreamPlayer = _players[idx]
			reused.stop()
			_fading.erase(entry)
			return reused
	var fresh: AudioStreamPlayer = AudioStreamPlayer.new()
	fresh.name = "BgmPlayer%d" % _players.size()
	add_child(fresh)
	_players.append(fresh)
	return fresh


func _begin_fade_out_active() -> void:
	if _headless_active:
		_headless_active = false
		_fading.clear()
		_active_index = -1
		_active_elapsed = 0.0
		_active_fade_duration = 0.0
		return
	if _active_index < 0 or _active_index >= _players.size():
		_active_index = -1
		return
	var player: AudioStreamPlayer = _players[_active_index]
	if player != null and is_instance_valid(player) and player.playing:
		var already := false
		for entry: Dictionary in _fading:
			if int(entry.get("index", -1)) == _active_index:
				already = true
				break
		if not already:
			_fading.append({
				"index": _active_index,
				"elapsed": 0.0,
				"duration": maxf(crossfade_seconds, 0.05),
				"start_db": player.volume_db,
			})
	_active_index = -1
	_active_elapsed = 0.0
	_active_fade_duration = 0.0


func _process(delta: float) -> void:
	var dt: float = maxf(delta, 0.0)
	var target_db: float = _target_db()
	if _active_index >= 0 and _active_index < _players.size():
		var active: AudioStreamPlayer = _players[_active_index]
		if active != null and is_instance_valid(active) and (active.playing or _headless_active):
			if _active_fade_duration > 0.0:
				_active_elapsed = minf(_active_elapsed + dt, _active_fade_duration)
				if _volume_linear() <= 0.0:
					active.volume_db = SILENCE_DB
				else:
					var ratio: float = _active_elapsed / _active_fade_duration
					active.volume_db = lerpf(SILENCE_DB, target_db, ratio)
				if _active_elapsed >= _active_fade_duration:
					_active_fade_duration = 0.0
					active.volume_db = target_db
			else:
				active.volume_db = target_db
	if _fading.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for entry: Dictionary in _fading:
		var idx: int = int(entry.get("index", -1))
		var elapsed: float = float(entry.get("elapsed", 0.0)) + dt
		var duration: float = maxf(float(entry.get("duration", 0.05)), 0.05)
		entry["elapsed"] = elapsed
		var keep: bool = true
		if idx >= 0 and idx < _players.size():
			var player: AudioStreamPlayer = _players[idx]
			if player != null and is_instance_valid(player):
				if elapsed >= duration:
					player.stop()
					player.stream = null
					keep = false
				else:
					var ratio: float = 1.0 - elapsed / duration
					var start_db: float = float(entry.get("start_db", target_db))
					player.volume_db = lerpf(SILENCE_DB, start_db, clampf(ratio, 0.0, 1.0))
		else:
			keep = false
		if keep:
			remaining.append(entry)
	_fading = remaining


## 立即停止全部 BGM（退出场景/调试用）；不产生任何错误或警告。
func stop_all() -> void:
	_fading.clear()
	_headless_active = false
	for player: AudioStreamPlayer in _players:
		if player != null and is_instance_valid(player):
			player.stop()
			player.stream = null
	_active_index = -1
	_active_elapsed = 0.0
	_active_fade_duration = 0.0
	_current_slot = &""
	_current_path = ""


## 测试/调试用：当前播放器数量（零曲目静默时通常为 0）。
func get_player_count() -> int:
	return _players.size()
