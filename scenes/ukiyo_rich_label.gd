extends RichTextLabel
## 第 10C / 12 棒：浮世绘和纸语义自动上色 + 极性感知 + 选择性粗体 RichTextLabel。
## 两段式管线：
## 1) 先转义：将原始纯文本中的所有 "[" 替换为 "[lb]"，彻底防止 34 条 "[需…]" 及其他方括号内容被误判为 BBCode 标签。
## 2) 再上色：单遍非重叠最长匹配注入合法 [color=...] 与选择性 [b][color=...]...[/color][/b] 标签。
## 严禁将本组件接入 224 条事件卡的剧情正文段落（EventBodyLabel）。

const FONT_REGULAR: FontFile = preload("res://assets/fonts/touhouark_serif_regular.otf")
const FONT_BOLD: FontFile = preload("res://assets/fonts/touhouark_serif_bold.otf")

const PALETTE_DARK := {
	"G": "#9ad6a8", # 青玉绿（正向收益 / 负向指标降低）
	"R": "#e0705f", # 朱红（减益 / 负向指标升高 / 关键警报）
	"A": "#e0a86a", # 琥珀（资源成本 / 前置条件 / 9D 护栏）
	"I": "#9fb0c8", # 靛青（时效词）
	"T": "#e6cf96", # 纸金（机制词 / 觉醒专武 / 纯时长 / 兜底带符号数）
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

## 正向指标词表：+ 为增益绿（G），-/−/– 为减益红（R）。
const POSITIVE_METRICS_PATTERN := "(?:全船|今夜|夜间|黎明|天内|同舱|每日|基础|初始|额外|破洞)?(?:废料产出|废料获取|废料收益|废料倍率|日结废料|船体上限|船体耐久|船体回复|船体|排水效率|排水速度|排水量|排水|抽水效率|抽水速度|抽水量|抽水|泵效|复电速度|修补速度|抢修速度|维修速度|作业速度|抢修|修补|舀水速度|舀水效率|舀水|移动速度|行走速度|攀爬速度|移速|幸运闪避船体损伤|闪避船体损伤|幸运闪避|闪避概率|闪避率|免损率|减伤率|格挡率|跳闸延时缓冲|延时缓冲|跳闸阈值|跳闸线|过载缓冲|宽限时间|护电时长|行动点|编制上限)"

## 负向（极性翻转）指标词表：-/−/– 为增益绿（G），+ 为减益红（R）。
const NEGATIVE_METRICS_PATTERN := "(?:全船|今夜|夜间|天内|同舱|危机|破洞|底舱破口与涌浪|破口|底舱|外缘舱浪压|涌浪|浪压|雷暴|建造|船体|全舰)?(?:建造废料消耗|废料消耗|建造造价|建造花费|建造成本|造价|成本|花费|费用|消耗|进水速率|进水速度|进水率|进水|灌水速率|灌水率|漏水速率|漏水率|积水速率|沉没压力|沉没速度|受击伤害|泡水伤害|泡水伤|船体耐久损耗|船体损耗|伤害|损耗|灾害频率|危机频率|危机刷新倍率|危机倍率|刷新倍率|刷新频率|修补耗时|修补用时|抢修耗时|作业耗时|合闸用时|合闸耗时|复位用时|复位耗时|复电耗时|跳闸概率|跳闸率|短路概率|短路率|打滑概率|打滑率|倾覆速度)"

const SIGNED_VALUE_PATTERN := "[+\\-−–]\\d+(?:\\.\\d+)?\\s*(?:%|s|秒)?(?:/[+\\-−–]\\d+(?:\\.\\d+)?\\s*(?:%|s|秒)?)*(?:\\s*个百分点)?"

static var _rules_cache: Array[Dictionary] = []


func _init() -> void:
	bbcode_enabled = true
	fit_content = true
	scroll_active = false
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_text_variation(&"BodyLabel")


## 应用全局 Theme 四级字阶（HeadingLabel 26 / SubheadingLabel 16 / BodyLabel 14 / CaptionLabel 12），
## 同时确保 bold_font 始终落到 touhouark_serif_bold.otf，绝不与 Regular 混用。
func set_text_variation(variation: StringName) -> void:
	theme_type_variation = variation
	var project_theme: Theme = ThemeDB.get_project_theme()
	var normal_font: Font = null
	var bold_font: Font = null
	var target_size: int = 14
	var target_color: Color = Color(0.909804, 0.862745, 0.752941, 1.0)
	if project_theme != null:
		if project_theme.has_font("font", variation):
			normal_font = project_theme.get_font("font", variation)
		elif project_theme.has_font("normal_font", "RichTextLabel"):
			normal_font = project_theme.get_font("normal_font", "RichTextLabel")
		if project_theme.has_font("bold_font", "RichTextLabel"):
			bold_font = project_theme.get_font("bold_font", "RichTextLabel")
		if project_theme.has_font_size("font_size", variation):
			target_size = project_theme.get_font_size("font_size", variation)
		if project_theme.has_color("font_color", variation):
			target_color = project_theme.get_color("font_color", variation)
	if normal_font == null:
		normal_font = FONT_REGULAR
	if bold_font == null:
		bold_font = FONT_BOLD
	add_theme_font_override("normal_font", normal_font)
	add_theme_font_override("bold_font", bold_font)
	if target_size > 0:
		add_theme_font_size_override("normal_font_size", target_size)
		add_theme_font_size_override("bold_font_size", target_size)
	add_theme_color_override("default_color", target_color)


## 设置原始纯文本并自动执行两段式转义 + 极性感知上色 + 选择性粗体。
func set_semantic_text(raw_text: String, theme_variant: StringName = &"dark", include_mechanic_words: bool = true) -> void:
	text = format_semantic_bbcode(raw_text, theme_variant, include_mechanic_words)


## 轻量通用富文本 Tooltip 构造工厂（零全局 class_name）。
## 自动限制最大宽度并启用智能换行，防超长单行撑出屏幕。
static func make_tooltip_panel(for_text: String, variant: StringName = &"dark", max_width: float = 360.0) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "UkiyoTooltipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	if variant == &"washi":
		sb.bg_color = Color(0.937255, 0.894118, 0.784314, 0.98)
		sb.border_color = Color(0.431373, 0.337255, 0.227451, 0.92)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
	else:
		sb.bg_color = Color(0.0745098, 0.113725, 0.168627, 0.96)
		sb.border_color = Color(0.768627, 0.658824, 0.427451, 0.85)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(5)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", sb)

	var rich := new()
	rich.name = "TooltipRichLabel"
	rich.set_text_variation(&"InkBodyLabel" if variant == &"washi" else &"BodyLabel")
	rich.add_theme_font_size_override("normal_font_size", 13)
	rich.add_theme_font_size_override("bold_font_size", 13)
	rich.set_semantic_text(for_text, variant)

	var measure_font: Font = rich.get_theme_font("normal_font")
	if measure_font == null:
		measure_font = FONT_REGULAR
	var max_line_w: float = 0.0
	for line: String in for_text.split("\n"):
		var line_w: float = measure_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		if line_w > max_line_w:
			max_line_w = line_w
	var clamped_w: float = clampf(ceilf(max_line_w) + 16.0, 96.0, maxf(max_width, 160.0))
	rich.custom_minimum_size = Vector2(clamped_w, 0.0)
	panel.add_child(rich)
	return panel


static func format_modifier_polarity_bbcode(label_text: String, delta_text: String, polarity_color: Color) -> String:
	var col_hex: String = "#" + polarity_color.to_html(false)
	var noun_esc: String = label_text.replace("[", "[lb]").replace("]", "[rb]")
	var delta_esc: String = delta_text.replace("[", "[lb]").replace("]", "[rb]")
	return "[color=%s]%s[/color] [b][color=%s]%s[/color][/b]" % [col_hex, noun_esc, col_hex, delta_esc]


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
		# R0: [需...] 前置条件标签（已转义为 [lb]需...]），琥珀色加粗
		{"id": "R0", "priority": 0, "rx": _compile_regex("\\[lb\\]需[^\\]]*\\]")},
		# G9D: 9D 护栏生效提示，琥珀色加粗
		{"id": "G9D", "priority": 0, "rx": _compile_regex("9D\\s*护栏|护栏生效|护栏钳制")},
		# NEG_NOUN: 负向指标 名词在前（如 造价 -20% / 进水速率 +20% / 修补耗时 -20%），-绿 +红 且数值加粗
		{"id": "NEG_NOUN", "priority": 1, "rx": _compile_regex("(" + NEGATIVE_METRICS_PATTERN + "\\s*)(" + SIGNED_VALUE_PATTERN + ")")},
		# NEG_VAL: 负向指标 数值在前（如 -20% 造价 / +20% 进水速率 / -15% 受击伤害），-绿 +红 且数值加粗
		{"id": "NEG_VAL", "priority": 1, "rx": _compile_regex("(" + SIGNED_VALUE_PATTERN + ")(\\s*" + NEGATIVE_METRICS_PATTERN + ")")},
		# POS_NOUN: 正向指标 名词在前（如 废料产出 +20% / 船体上限 +2 / 泵效 -20% / 跳闸阈值 +10%），+绿 -红 且数值加粗
		{"id": "POS_NOUN", "priority": 1, "rx": _compile_regex("(" + POSITIVE_METRICS_PATTERN + "\\s*)(" + SIGNED_VALUE_PATTERN + ")")},
		# POS_VAL: 正向指标 数值在前（如 +20% 废料产出 / -20% 泵效 / +15% 移速），+绿 -红 且数值加粗
		{"id": "POS_VAL", "priority": 1, "rx": _compile_regex("(" + SIGNED_VALUE_PATTERN + ")(\\s*" + POSITIVE_METRICS_PATTERN + ")")},
		# R1: 废料 ±N（名词淡金，数值 +G / -A 且加粗）
		{"id": "R1", "priority": 2, "rx": _compile_regex("(废料\\s*)(" + SIGNED_VALUE_PATTERN + ")")},
		{"id": "R1_VAL", "priority": 2, "rx": _compile_regex("(" + SIGNED_VALUE_PATTERN + ")(\\s*废料)")},
		# R2: (奉纳玉|灵玉|玉) ±N（名词青色，数值 +G / -A 且加粗）
		{"id": "R2", "priority": 2, "rx": _compile_regex("((?:奉纳玉|灵玉)\\s*)(" + SIGNED_VALUE_PATTERN + ")")},
		{"id": "R2_VAL", "priority": 2, "rx": _compile_regex("(" + SIGNED_VALUE_PATTERN + ")(\\s*(?:奉纳玉|灵玉|玉))")},
		# R9a: 危机刷新倍率无符号或带符号兜底
		{"id": "R9a", "priority": 2, "rx": _compile_regex("危机刷新倍率\\s*[+\\-−–]?\\d+(?:\\.\\d+)?%?")},
		# R9b: 倍率表达式（×1.5 / x1.5 / 1.35×），纸金加粗
		{"id": "R9b", "priority": 2, "rx": _compile_regex("(?:[×xX]\\d+(?:\\.\\d+)?|\\d+(?:\\.\\d+)?×)")},
		# ALERT: 关键警报 / 倾覆 / 跳闸提示词，朱红加粗
		{"id": "ALERT", "priority": 3, "rx": _compile_regex("电源跳闸|船体受损|倾覆|跳闸|短路")},
		# SIG_NAME: 简短觉醒 / 专武书名号名称（2~12 字且不含句读，避免整句加粗），纸金加粗
		{"id": "SIG_NAME", "priority": 3, "rx": _compile_regex("「[^」\\n，。！？、；：]{2,12}」")},
		# R10: 时效词（靛青，不加粗）
		{"id": "R10", "priority": 4, "rx": _compile_regex("今夜|当夜|\\d+\\s*天内|本局|永久|每日|黎明")},
		# R11_BOLD: 高危夜态 / 觉醒专武重点词（纸金加粗）
		{"id": "R11_BOLD", "priority": 4, "rx": _compile_regex("高潮夜|终局夜|大异变夜|高危夜|觉醒|专武")},
		# R11: 其余机制词（纸金，不加粗）
		{"id": "R11", "priority": 5, "rx": _compile_regex("羁绊|进化|名作|奇观|图鉴|登船|招募|编制|互斥|每船限")},
		# R12: 比较词与极值词（青灰）
		{"id": "R12", "priority": 6, "rx": _compile_regex(">=|≥|≤|最多|最少|上限|封顶|保底|翻倍|减半")},
		# R13: 纯时长 Ns / N 秒（无符号）
		{"id": "R13", "priority": 7, "rx": _compile_regex("(?<![+\\-−–\\d.])\\d+(?:\\.\\d+)?\\s*(?:s|秒)")},
		# FALLBACK: 无名词的带符号数值（纸金加粗，不误染绿/红）
		{"id": "FALLBACK", "priority": 8, "rx": _compile_regex(SIGNED_VALUE_PATTERN)},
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
		if (rule_id == "R11" or rule_id == "R11_BOLD") and not include_mechanic_words:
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
	match id:
		"R0", "G9D":
			return "[b][color=%s]%s[/color][/b]" % [pal["A"], full]
		"POS_NOUN":
			var pos_col: String = pal["G"] if g2.begins_with("+") else pal["R"]
			return "%s[b][color=%s]%s[/color][/b]" % [g1, pos_col, g2]
		"POS_VAL":
			var pos_col_v: String = pal["G"] if g1.begins_with("+") else pal["R"]
			return "[b][color=%s]%s[/color][/b]%s" % [pos_col_v, g1, g2]
		"NEG_NOUN":
			# 负向指标：减号为增益绿（G），加号为减益红（R）
			var neg_col: String = pal["R"] if g2.begins_with("+") else pal["G"]
			return "%s[b][color=%s]%s[/color][/b]" % [g1, neg_col, g2]
		"NEG_VAL":
			var neg_col_v: String = pal["R"] if g1.begins_with("+") else pal["G"]
			return "[b][color=%s]%s[/color][/b]%s" % [neg_col_v, g1, g2]
		"R1":
			var scrap_col: String = pal["G"] if g2.begins_with("+") else pal["A"]
			return "[color=%s]%s[/color][b][color=%s]%s[/color][/b]" % [pal["T"], g1, scrap_col, g2]
		"R1_VAL":
			var scrap_col_v: String = pal["G"] if g1.begins_with("+") else pal["A"]
			return "[b][color=%s]%s[/color][/b][color=%s]%s[/color]" % [scrap_col_v, g1, pal["T"], g2]
		"R2":
			var jade_col: String = pal["G"] if g2.begins_with("+") else pal["A"]
			return "[color=%s]%s[/color][b][color=%s]%s[/color][/b]" % [pal["J"], g1, jade_col, g2]
		"R2_VAL":
			var jade_col_v: String = pal["G"] if g1.begins_with("+") else pal["A"]
			return "[b][color=%s]%s[/color][/b][color=%s]%s[/color]" % [jade_col_v, g1, pal["J"], g2]
		"R9a", "ALERT":
			return "[b][color=%s]%s[/color][/b]" % [pal["R"], full]
		"R9b", "SIG_NAME", "R11_BOLD", "FALLBACK":
			return "[b][color=%s]%s[/color][/b]" % [pal["T"], full]
		"R11", "R13":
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
