extends Button
## 第 12 棒：轻量富文本自定义 Tooltip 按钮（零全局 class_name）。
## 保持 tooltip_text 纯文本契约不变，实机悬停自动渲染 UkiyoRichLabel 语义色与粗体。

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")

var tooltip_variant: StringName = &"dark"
var tooltip_max_width: float = 360.0


func _make_custom_tooltip(for_text: String) -> Object:
	if for_text.strip_edges().is_empty():
		return null
	return UkiyoRichLabel.make_tooltip_panel(for_text, tooltip_variant, tooltip_max_width)
