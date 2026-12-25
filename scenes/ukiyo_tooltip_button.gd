extends Button
## 第 12 棒：轻量富文本自定义 Tooltip 按钮（零全局 class_name）。
## 保持 tooltip_text 纯文本契约不变，实机悬停自动渲染 UkiyoRichLabel 语义色与粗体。

const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")

var tooltip_variant: StringName = &"dark"
var tooltip_max_width: float = 360.0


func _make_custom_tooltip(for_text: String) -> Object:
	if for_text.strip_edges().is_empty():
		return null
	var panel: PanelContainer = UkiyoRichLabel.make_tooltip_panel(for_text, tooltip_variant, tooltip_max_width)
	if panel != null:
		var theme_script = load("res://scenes/ui_theme_ukiyoe.gd")
		if theme_script != null:
			if tooltip_variant == &"washi":
				theme_script.apply_washi_panel(panel, Vector4(10.0, 6.0, 10.0, 6.0), 44.0)
			else:
				theme_script.apply_cedar_panel(panel, Vector4(10.0, 6.0, 10.0, 6.0), 28.0)
	return panel
