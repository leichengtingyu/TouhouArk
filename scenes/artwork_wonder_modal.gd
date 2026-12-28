extends Control

const UkiyoThemePack = preload("res://scenes/ui_theme_ukiyoe.gd")
## 名作展示独立画框；与画廊共用详情及模态生命周期。

var card: PanelContainer
var title: Label
var badge: Label
var attribution: Label
var detail: ArtworkDetailView
var confirm: Button

static func should_show(mode: String, first_global: bool) -> bool:
	return mode == "all" or (mode == "new_only" and first_global)


func build(close: Callable, style: StyleBoxFlat) -> void:
	name = "WonderLayer"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	card = PanelContainer.new()
	card.name = "WonderCard"
	card.custom_minimum_size = Vector2(960, 644)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	title = Label.new()
	title.name = "WonderHeading"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"HeadingLabel"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := PanelContainer.new()
	UkiyoThemePack.apply_washi_panel(paper, Vector4(12, 4, 12, 4))
	box.add_child(paper)
	var paper_body := VBoxContainer.new()
	paper.add_child(paper_body)
	var heading_row := HBoxContainer.new()
	heading_row.alignment = BoxContainer.ALIGNMENT_CENTER
	paper_body.add_child(heading_row)
	UkiyoThemePack.apply_washi_label(title, UkiyoThemePack.INK_MID, true)
	heading_row.add_child(title)
	badge = Label.new()
	badge.name = "WonderBadge"
	badge.theme_type_variation = &"CaptionLabel"
	UkiyoThemePack.apply_washi_label(badge, UkiyoThemePack.INK_MID, true)
	heading_row.add_child(badge)
	attribution = Label.new()
	attribution.name = "WonderAttribution"
	attribution.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	attribution.theme_type_variation = &"CaptionLabel"
	UkiyoThemePack.apply_washi_label(attribution, UkiyoThemePack.INK_MID)
	attribution.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	paper_body.add_child(attribution)
	detail = ArtworkDetailView.new()
	detail.name = "WonderDetail"
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.custom_minimum_size = Vector2(0, 480)
	box.add_child(detail)
	confirm = Button.new()
	confirm.name = "WonderConfirm"
	confirm.text = "收入画廊 [Space]"
	confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UkiyoThemePack.apply_cinnabar_button(confirm, 20.0, 4.0)
	confirm.pressed.connect(close)
	box.add_child(confirm)
