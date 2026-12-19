extends RichTextLabel
## 第 10C 棒：浮世绘和纸语义自动上色 RichTextLabel。
## 两段式管线：
## 1) 先转义：将原始纯文本中的所有 "[" 替换为 "[lb]"，彻底防止 34 条 "[需…]" 及其他方括号内容被误判为 BBCode 标签。
## 2) 再上色：严格按 docs/overnight_audit_9c_10_balance.md §3.4 的 R0-R13 规则做单遍非重叠最长匹配注入合法 [color=...] 标签。
## 严禁将本组件接入 224 条事件卡的剧情正文段落（EventBodyLabel）。

const PALETTE_DARK := {
	"G": "#9ad6a8", # 青玉绿（正向收益 / 耗时或进水下降）
	"R": "#e0705f", # 朱红（负面 / 船体损耗 / 耗时或进水上升）
	"A": "#e0a86a", # 琥珀（资源成本 / 前置条件）
	"I": "#9fb0c8", # 靛青（时效词）
	"T": "#e6cf96", # 纸金（机制词 / 纯时长 / 兜底带符号数）
	"M": "#8794a8", # 青灰（比较与极值词）
	"J": "#7fd4c8", # 奉纳玉 / 灵玉青
}

const PALETTE_WASHI := {
	"G": "#24663c", # 深青玉（和纸浅底高对比度）
	"R": "#9c2d20", # 深朱红
	"A": "#854d0e", # 深琥珀
	"I": "#2f4d6d", # 深靛青
	"T": "#6b4b12", # 深纸金
	"M": "#485666", # 深青灰
	"J": "#18635c", # 深玉青
}

static var _rules_cache: Array[Dictionary] = []


func _init() -> void:
	bbcode_enabled = true
	fit_content = true
	scroll_active = false
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_text_variation(&"BodyLabel")


## 应用全局 Theme 四级字阶（HeadingLabel 26 / SubheadingLabel 16 / BodyLabel 14 / CaptionLabel 12）。
func set_text_variation(variation: StringName) -> void:
	theme_type_variation = variation
	var project_theme: Theme = ThemeDB.get_project_theme()
	if project_theme == null:
		return
	var target_font: Font = project_theme.get_font("font", variation)
	var target_size: int = project_theme.get_font_size("font_size", variation)
	var target_color: Color = project_theme.get_color("font_color", variation)
	if target_font != null:
		add_theme_font_override("normal_font", target_font)
		add_theme_font_override("bold_font", target_font)
	if target_size > 0:
		add_theme_font_size_override("normal_font_size", target_size)
		add_theme_font_size_override("bold_font_size", target_size)
	add_theme_color_override("default_color", target_color)


## 设置原始纯文本并自动执行两段式转义 + R0-R13 语义上色。
func set_semantic_text(raw_text: String, theme_variant: StringName = &"dark", include_mechanic_words: bool = true) -> void:
	text = format_semantic_bbcode(raw_text, theme_variant, include_mechanic_words)


static func _get_palette(theme_variant: StringName) -> Dictionary:
	return PALETTE_WASHI if theme_variant == &"washi" else PALETTE_DARK


static func _compile_regex(pattern: String) -> RegEx:
	var rx := RegEx.new()
	rx.compile(pattern)
	return rx


static func _ensure_rules() -> void:
	if not _rules_cache.is_empty():
		return
	# 单遍非重叠扫描规则表：priority 越小越先抢占（同起点按最长匹配胜出）。
	_rules_cache = [
		# R0: 行首 [需...] 前置条件（已转义为 [lb]需...]）
		{"id": "R0", "priority": 0, "rx": _compile_regex("^\\[lb\\]需[^\\]]*\\]")},
		# R1: 废料 ±N（名词淡金，数值 +G / -A）
		{"id": "R1", "priority": 1, "rx": _compile_regex("(废料\\s*)([+-]\\d+(?:\\.\\d+)?)")},
		# R2: (奉纳玉|灵玉) ±N（名词青色，数值 +G / -A）
		{"id": "R2", "priority": 1, "rx": _compile_regex("((?:奉纳玉|灵玉)\\s*)([+-]\\d+(?:\\.\\d+)?)")},
		# R3: 船体(耐久)? ±N（+G / -R）
		{"id": "R3", "priority": 1, "rx": _compile_regex("(船体(?:耐久)?\\s*)([+-]\\d+(?:\\.\\d+)?)")},
		# R4: …修补耗时 ±Ns/%（不良名词：-G / +R）
		{"id": "R4", "priority": 1, "rx": _compile_regex("((?:全船|今夜|危机|破洞)?修补耗时\\s*)([+-]\\d+(?:\\.\\d+)?\\s*(?:s|秒|%)?)")},
		# R5: …进水(速)?率 ±N%（不良名词：-G / +R）
		{"id": "R5", "priority": 1, "rx": _compile_regex("((?:全船|今夜|破洞)?进水(?:速)?率\\s*)([+-]\\d+(?:\\.\\d+)?\\s*%?)")},
		# R6: …排水效率 ±N%（+G / -R）
		{"id": "R6", "priority": 1, "rx": _compile_regex("((?:全船|今夜)?排水效率\\s*)([+-]\\d+(?:\\.\\d+)?\\s*%?)")},
		# R7b: 跳闸率/概率 ±N%（不良名词：-G / +R）
		{"id": "R7b", "priority": 1, "rx": _compile_regex("((?:今夜|天内|全船)?跳闸(?:概率|率)\\s*)([+-]\\d+(?:\\.\\d+)?\\s*%?)")},
		# R7: …跳闸阈值 ±N%（+G / -R）
		{"id": "R7", "priority": 1, "rx": _compile_regex("((?:今夜|天内|全船)?跳闸阈值\\s*)([+-]\\d+(?:\\.\\d+)?\\s*%?)")},
		# R8: …泵效 ±N%（+G / -R）
		{"id": "R8", "priority": 1, "rx": _compile_regex("((?:今夜|天内|同舱|全船)?泵效\\s*)([+-]\\d+(?:\\.\\d+)?\\s*%?)")},
		# R9: 危机刷新倍率 +N% / ×N.N
		{"id": "R9a", "priority": 1, "rx": _compile_regex("危机刷新倍率\\s*[+-]?\\d+(?:\\.\\d+)?%?")},
		{"id": "R9b", "priority": 2, "rx": _compile_regex("×\\d+(?:\\.\\d+)?")},
		# R10: 时效词
		{"id": "R10", "priority": 3, "rx": _compile_regex("今夜|当夜|\\d+\\s*天内|本局|永久|每日|黎明")},
		# R11: 机制词（仅 description / summary 类字段开启）
		{"id": "R11", "priority": 4, "rx": _compile_regex("高潮夜|终局夜|大异变夜|羁绊|觉醒|进化|专武|名作|奇观|图鉴|登船|招募|编制|互斥|每船限")},
		# R12: 比较词与极值词
		{"id": "R12", "priority": 5, "rx": _compile_regex(">=|≥|≤|最多|最少|上限|封顶|保底|翻倍|减半")},
		# R13: 纯时长 Ns / N 秒（无符号）
		{"id": "R13", "priority": 6, "rx": _compile_regex("(?<![+\\-\\d.])\\d+(?:\\.\\d+)?\\s*(?:s|秒)")},
		# 兜底：无名词的带符号数值（淡金，不着绿/红防误染）
		{"id": "FALLBACK", "priority": 7, "rx": _compile_regex("[+-]\\d+(?:\\.\\d+)?%?")},
	]


## 无状态纯函数：两段式管线（先转义 "[" -> "[lb]"，再单遍非重叠注入合法 BBCode）。
## 不依赖场景树，可直接被无头单元测试调用。
static func format_semantic_bbcode(raw_text: String, theme_variant: StringName = &"dark", include_mechanic_words: bool = true) -> String:
	if raw_text.is_empty():
		return ""
	_ensure_rules()
	var pal: Dictionary = _get_palette(theme_variant)
	# 第一段：彻底转义 "[" 为 "[lb]"，防止 [需...] 或其他方括号被误判为 BBCode 标签。
	var escaped: String = raw_text.replace("[", "[lb]")

	# 收集全部候选命中区间（全部基于纯 escaped 文本索引，永不接触已生成的标签）。
	var candidates: Array[Dictionary] = []
	for rule: Dictionary in _rules_cache:
		var rule_id: String = str(rule["id"])
		if rule_id == "R11" and not include_mechanic_words:
			continue
		var rx: RegEx = rule["rx"] as RegEx
		var matches: Array[RegExMatch] = rx.search_all(escaped)
		for m: RegExMatch in matches:
			var s: int = m.get_start()
			var e: int = m.get_end()
			if e <= s:
				continue
			candidates.append({
				"start": s,
				"end": e,
				"len": e - s,
				"priority": int(rule["priority"]),
				"id": rule_id,
				"text": m.get_string(0),
				"g1": m.get_string(1) if m.get_group_count() >= 1 else "",
				"g2": m.get_string(2) if m.get_group_count() >= 2 else "",
			})

	# 排序：起点升序 → 长度降序（最长匹配优先）→ 规则优先级升序。
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["start"]) != int(b["start"]):
			return int(a["start"]) < int(b["start"])
		if int(a["len"]) != int(b["len"]):
			return int(a["len"]) > int(b["len"])
		return int(a["priority"]) < int(b["priority"])
	)

	# 第二段：单遍非重叠拼接，彻底杜绝标签互相嵌套破坏。
	var out: String = ""
	var cursor: int = 0
	for cand: Dictionary in candidates:
		var s: int = int(cand["start"])
		var e: int = int(cand["end"])
		if s < cursor:
			continue
		if s > cursor:
			out += escaped.substr(cursor, s - cursor)
		out += _render_match(cand, pal)
		cursor = e
	if cursor < escaped.length():
		out += escaped.substr(cursor)
	return out


static func _render_match(cand: Dictionary, pal: Dictionary) -> String:
	var id: String = str(cand["id"])
	var full: String = str(cand["text"])
	var g1: String = str(cand["g1"])
	var g2: String = str(cand["g2"])
	var is_plus: bool = g2.begins_with("+")
	match id:
		"R0":
			return "[b][color=%s]%s[/color][/b]" % [pal["A"], full]
		"R1":
			var num_col: String = pal["G"] if is_plus else pal["A"]
			return "[color=%s]%s[/color][color=%s]%s[/color]" % [pal["T"], g1, num_col, g2]
		"R2":
			var jade_col: String = pal["G"] if is_plus else pal["A"]
			return "[color=%s]%s[/color][color=%s]%s[/color]" % [pal["J"], g1, jade_col, g2]
		"R3", "R6", "R7", "R8":
			var pos_col: String = pal["G"] if is_plus else pal["R"]
			return "%s[color=%s]%s[/color]" % [g1, pos_col, g2]
		"R4", "R5", "R7b":
			# 不良指标名词：减号为绿（好），加号为红（坏）
			var inv_col: String = pal["R"] if is_plus else pal["G"]
			return "%s[color=%s]%s[/color]" % [g1, inv_col, g2]
		"R9a":
			return "[color=%s]%s[/color]" % [pal["R"], full]
		"R9b", "R11", "R13", "FALLBACK":
			return "[color=%s]%s[/color]" % [pal["T"], full]
		"R10":
			return "[color=%s]%s[/color]" % [pal["I"], full]
		"R12":
			return "[color=%s]%s[/color]" % [pal["M"], full]
	return full


## 校验 BBCode 标签闭合合法性：所有开启的 [color=...]/[b] 必须严格栈式闭合，无残留未闭合标签。
static func validate_bbcode_tags(bbcode: String) -> bool:
	var stack: Array[String] = []
	var rx := _compile_regex("\\[([^\\[\\]]+)\\]")
	for m: RegExMatch in rx.search_all(bbcode):
		var token: String = m.get_string(1)
		if token == "lb" or token == "rb":
			continue
		if token.begins_with("/"):
			var closing: String = token.substr(1)
			if stack.is_empty() or stack.back() != closing:
				return false
			stack.pop_back()
		elif token == "b":
			stack.append("b")
		elif token.begins_with("color="):
			stack.append("color")
		else:
			# 严禁存在未转义或未知的 BBCode 标签
			return false
	return stack.is_empty()


## 还原 BBCode 字符串为玩家最终可见的纯文本（用于核对无丢字、无误判）。
static func to_visible_text(bbcode: String) -> String:
	var rx := _compile_regex("\\[(?:/color|/b|color=[^\\]]+|b)\\]")
	var stripped: String = rx.sub(bbcode, "", true)
	return stripped.replace("[lb]", "[").replace("[rb]", "]")
