class_name ConfigLoader
extends RefCounted
## 配置数据读取工具：把 data/*.json 读成 Dictionary，并提供类型化取值。
##
## 约定：
## - 读取或取值失败一律 push_error 并返回兜底值，绝不静默返回 0。
## - JSON 里的数字一律是 float，本类负责按目标类型转换并校验。

const M1_CONFIG_PATH: String = "res://data/m1_config.json"
const BLOCKS_DATA_PATH: String = "res://data/blocks_data.json"


## 读取一个顶层为 JSON 对象的配置文件；失败返回空 Dictionary。
static func load_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("ConfigLoader: 配置文件不存在 -> %s" % path)
		return {}

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("ConfigLoader: 无法打开配置文件 -> %s（错误码 %d）" % [path, FileAccess.get_open_error()])
		return {}
	var text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		push_error("ConfigLoader: JSON 解析失败 -> %s（第 %d 行：%s）" % [
			path, json.get_error_line(), json.get_error_message()
		])
		return {}

	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY:
		push_error("ConfigLoader: 配置文件顶层必须是 JSON 对象 -> %s" % path)
		return {}
	return data as Dictionary


## 取子对象（如 config["grid"]）；缺失或类型不对时返回空 Dictionary 并报错。
static func get_dict(source: Dictionary, key: String) -> Dictionary:
	if not source.has(key):
		push_error("ConfigLoader: 缺少字段 '%s'" % key)
		return {}
	var value: Variant = source[key]
	if typeof(value) != TYPE_DICTIONARY:
		push_error("ConfigLoader: 字段 '%s' 应为 JSON 对象" % key)
		return {}
	return value as Dictionary


## 取整数字段；缺失、非数字或带小数时返回 fallback 并报错。
static func get_int(source: Dictionary, key: String, fallback: int) -> int:
	var number: float = _get_number(source, key)
	if is_nan(number):
		return fallback
	if number != floorf(number):
		push_error("ConfigLoader: 字段 '%s' 应为整数，实际为 %s" % [key, number])
		return fallback
	return int(number)


## 取浮点字段；缺失或非数字时返回 fallback 并报错。
static func get_float(source: Dictionary, key: String, fallback: float) -> float:
	var number: float = _get_number(source, key)
	if is_nan(number):
		return fallback
	return number


## 取出数字并统一转成 float；失败返回 NAN。
static func _get_number(source: Dictionary, key: String) -> float:
	if not source.has(key):
		push_error("ConfigLoader: 缺少字段 '%s'" % key)
		return NAN

	var value: Variant = source[key]
	var kind: int = typeof(value)
	if kind != TYPE_INT and kind != TYPE_FLOAT:
		push_error("ConfigLoader: 字段 '%s' 应为数字" % key)
		return NAN

	var number: float = float(value)
	if is_nan(number) or is_inf(number):
		push_error("ConfigLoader: 字段 '%s' 不是有效数字" % key)
		return NAN
	return number
