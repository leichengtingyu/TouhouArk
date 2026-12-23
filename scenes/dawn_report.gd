extends Button
## 保留 Button.text 作为整张卡的无障碍摘要。分栏内容独立排版。
const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")

const INK := Color("342332")
const RUST := Color("98382a")
const GOLD := Color("ffdc78")
## 延迟到 setup() 创建并挂为子节点，避免未挂树实例析构时残留孤立节点。
var portrait: TextureRect
var close: Button
var fixed: Label
var restored: Label
var reward: RichTextLabel
var payout: RichTextLabel
var winner: Label
var actions: RichTextLabel


func _label(node: Label, caption: String, box: Rect2, points: int, color := INK) -> void:
	node.text = caption
	node.position = box.position
	node.size = box.size
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.clip_text = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_color_override("font_color", color)
	node.add_theme_font_size_override("font_size", points)
	add_child(node)


func _rich_label(node: RichTextLabel, box: Rect2, points: int, color := INK) -> void:
	node.fit_content = false
	node.scroll_active = false
	node.position = box.position
	node.size = box.size
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_color_override("default_color", color)
	node.add_theme_font_size_override("normal_font_size", points)
	node.add_theme_font_size_override("bold_font_size", points)
	add_child(node)


func setup() -> void:
	portrait = TextureRect.new()
	close = Button.new()
	fixed = Label.new()
	restored = Label.new()
	reward = UkiyoRichLabel.new()
	payout = UkiyoRichLabel.new()
	winner = Label.new()
	actions = UkiyoRichLabel.new()
	name = "DawnReport"
	clip_text = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(752, 212)
	for state in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_color_override("font_color", Color.TRANSPARENT)
	_label(Label.new(), "昨 夜 战 报", Rect2(0,12,752,44), 28, RUST)
	_label(Label.new(), "堵漏清障", Rect2(21,78,110,31), 17)
	_label(Label.new(), "复电", Rect2(131,78,110,31), 17)
	_label(fixed, "", Rect2(21,108,110,66), 43, RUST)
	_label(restored, "", Rect2(131,108,110,66), 43)
	_rich_label(reward, Rect2(252,83,208,40), 16, GOLD)
	_rich_label(payout, Rect2(252,123,208,47), 26, GOLD)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.position = Vector2(480,86)
	portrait.size = Vector2(78,86)
	add_child(portrait)
	# MVP 与角色全名分行显示，放宽右栏并关闭强裁切，21 名角色最长全名也能完整可读。
	_label(winner, "", Rect2(565,71,166,43), 16, RUST)
	winner.clip_text = false
	winner.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	winner.add_theme_constant_override("line_spacing", -2)
	_rich_label(actions, Rect2(560,116,171,62), 15, INK)
	close.text = "×"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.theme_type_variation = &"HeadingButton"
	close.add_theme_color_override("font_color", INK)
	close.add_theme_color_override("font_hover_color", RUST)
	close.position = Vector2(689,12)
	close.size = Vector2(44,42)
	close.tooltip_text = "收起战报"
	close.pressed.connect(hide)
	add_child(close)


func populate(game: Node, stats: Node, name_text: String, contribution: Dictionary) -> void:
	if fixed == null:
		return
	fixed.text = str(stats.repairs)
	restored.text = str(stats.resets)
	var base := int(game.voyage.climax_reward(game._cycle.day_index, not game.voyage.night_damaged).get("base", 0)) \
		if game.voyage.climax(game._cycle.day_index) else 0
	var reward_raw := "船体受损" if game.voyage.night_damaged else "无伤奖励  +%d 玉" % stats.bonus
	if base == 0 and stats.bonus == 0:
		reward_raw = "普通夜 · " + ("船体受损" if game.voyage.night_damaged else "无伤")
	reward.set_semantic_text(reward_raw, &"dark")
	payout.set_semantic_text("奉纳玉  +%d" % (base + stats.bonus), &"dark")
	winner.text = "MVP\n" + name_text
	var bail_vol: float = float(contribution.get("water_bailed_vol", 0.0))
	var actions_raw := "修补 %d   复电 %d\n舀水 %d%%" % [contribution.repairs_completed, contribution.breakers_reset, roundi(contribution.water_bailed_pct)]
	if bail_vol > 0.0:
		actions_raw += " · 排出 %.1f 格" % bail_vol
	portrait.texture = null
	if stats.mvp != &"":
		var card: Dictionary = game._crew.get_registry().get_card(stats.mvp)
		var art := str(card.get("art_key", stats.mvp))
		for key in [art, art.trim_prefix("crew_"), str(stats.mvp)]:
			portrait.texture = game._crew_art.get_texture(key + "_idle")
			if portrait.texture:
				break
	else:
		actions_raw = "昨夜平静"
	actions.set_semantic_text(actions_raw, &"washi")


func _draw() -> void:
	draw_rect(Rect2(0,6,752,212), Color("1d162a68"))
	draw_rect(Rect2(0,0,752,212), INK)
	draw_rect(Rect2(3,3,746,206), Color("855035"))
	draw_rect(Rect2(9,9,734,194), Color("f8e7c2"))
	for y in range(14,199,5):
		draw_line(Vector2(15,y),Vector2(737,y), Color("9262370a"), 1)
	draw_rect(Rect2(14,14,724,184), Color("ad7743"), false, 1)
	for x in [8,744]:
		for y in [8,204]:
			draw_circle(Vector2(x,y), 3, GOLD)
	for x in [72,472]:
		draw_line(Vector2(x,35),Vector2(x+208,35), RUST, 1.5)
	draw_line(Vector2(26,62),Vector2(726,62), INK, 2)
	draw_line(Vector2(131,85),Vector2(131,171), Color("ae8357"), 1)
	draw_rect(Rect2(248,74,216,106), INK)
	draw_rect(Rect2(253,79,206,96), GOLD, false, 1)
	draw_circle(Vector2(519,130), 42, Color("e8c694"))
	draw_arc(Vector2(519,130), 42, 0, TAU, 64, RUST, 2, true)
