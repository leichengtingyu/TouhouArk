extends CanvasLayer

var warning := Label.new()
var curtain := ColorRect.new()
var report := Label.new()
var resume := Button.new()
var restart := Button.new()


func setup(host: Node) -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(warning)
	warning.set_anchors_preset(Control.PRESET_TOP_WIDE)
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.offset_top = 110
	warning.add_theme_font_size_override("font_size", 24)
	warning.add_theme_color_override("font_color", Color("ffab70"))
	warning.add_theme_constant_override("outline_size", 6)
	warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warning.hide()
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.color = Color("07121cec")
	curtain.hide()
	var center := CenterContainer.new()
	curtain.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	center.add_child(box)
	box.add_theme_constant_override("separation", 18)
	box.add_child(report)
	report.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	report.add_theme_font_size_override("font_size", 22)
	box.add_child(resume)
	resume.text = "继续无尽航行"
	resume.pressed.connect(host.continue_endless)
	box.add_child(restart)
	restart.pressed.connect(host.restart_voyage)


func show_result(host: Node) -> void:
	warning.hide()
	curtain.show()
	var v = host.voyage
	var won: bool = v.run_state == "victory"
	var title := "航程胜利" if won else ("船体解体" if v.end_reason == "hull_destroyed" else "积水倾覆")
	var crew: CrewSystem = host._crew
	var evolved := int(crew.get_captain_card().get("form_id", "") != "")
	for member in crew.get_companions():
		evolved += int(member.card.get("form_id", "") != "")
	report.text = "%s\n\n存活 %d 天   ·   船体 %d / %d   ·   加权水位 %.1f%%\n在船 %d 人（含船长）   ·   已进化 %d 人   ·   甲板 %d 格\n高潮夜累计获得 %d 玉" % [
		title, v.survived_days, host._hazards.get_hull(), host._hazards.get_hull_max(),
		host.water_ratio() * 100.0, crew.get_companion_count() + 1, evolved,
		host._get_deck_cell_count(), v.jade_earned]
	if won:
		report.text += "\n" + host._hud.get_dawn_jade_reward_text()
	resume.visible = won
	restart.text = "重新开始新航行" if won else "重新开始"
	(resume if won else restart).grab_focus()
