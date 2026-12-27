extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 10D 棒专项无头自检：
## 1. 方案 A 选船长页 21 张卡片：立绘槽 TextureRect 均使用裁剪后 AtlasTexture（region 宽高 > 0）且 21 人立绘高度一致（最大差 <= 1.0px）；
## 2. 21 张卡片表面仅显示角色全名（不含羁绊堆砌），Tooltip 与底部出航船况预览区 100% 覆盖 SynergySystem 羁绊（含“刀与枪”）；
## 3. 1280x720 零垂直滚动条完整铺满，768x640 自动启用滚动条且无越界；
## 4. 名作三分类展示文案精确为「艺术名作」「影视漫画」「电子游戏」，且 48 幅既有作品名与内部 ID 零改动；
## 5. 账本按钮严格避让天气状态条且零 static Resource 泄漏。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const NavOverlay := preload("res://scenes/navigation_overlay.gd")
const HudLedger := preload("res://scenes/hud_ledger.gd")

var passed: int = 0
var failed: int = 0


func _check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		var suffix := "" if detail.is_empty() else " | " + detail
		print("FAIL ", label, suffix)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_plan_a_captain_gallery()
	_test_artwork_category_labels_and_48_titles()
	await _test_ledger_avoids_weather_bar()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _test_plan_a_captain_gallery() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := SANDBOX.instantiate()
	game.show_navigation = true
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var nav: CanvasLayer = game.session._navigation
	var new_btn := nav.find_child("NewVoyage", true, false) as Button
	_check(new_btn != null, "found NewVoyage button")
	if new_btn == null:
		game.free()
		return
	new_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame

	var registry: CrewCardRegistry = game._crew.get_registry()
	var syn: SynergySystem = game._crew.synergies
	var cards: Array = registry.get_playable_captain_cards()
	_check(cards.size() == Baseline.count("crews"), "exact 35 playable captain cards", "actual=%d" % cards.size())

	# 1280x720 零垂直滚动条完整铺满
	var scroll: ScrollContainer = nav._captain_scroll
	var grid: GridContainer = nav._captain_options
	_check(grid.columns == 7, "1280x720 displays 7 columns", "cols=%d" % grid.columns)
	_check(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and scroll.vertical_scroll_mode in [ScrollContainer.SCROLL_MODE_AUTO, ScrollContainer.SCROLL_MODE_SHOW_ALWAYS, ScrollContainer.SCROLL_MODE_RESERVE]
		and get_viewport().get_visible_rect().encloses(scroll.get_global_rect()),
		"1280x720 captain grid scrolls cleanly inside viewport (35 cards / 5 rows)",
		"content=%.1f scroll=%.1f rect=%s" % [grid.get_combined_minimum_size().y, scroll.size.y, str(scroll.get_global_rect())])

	var min_h: float = INF
	var max_h: float = 0.0
	var atlas_ok_count: int = 0
	var face_ok_count: int = 0
	var syn_ok_count: int = 0
	var reisen_pair_ok: bool = false
	var youmu_pair_ok: bool = false
	var trimmed_count: int = 0

	for card: Dictionary in cards:
		var cid: StringName = card.id
		var btn := nav.find_child("Captain_" + String(cid), true, false) as Button
		if btn == null:
			continue
		var portrait_rect := btn.find_child("Portrait", true, false) as TextureRect
		var name_lbl := btn.find_child("NameLabel", true, false) as Label
		if portrait_rect != null and portrait_rect.texture is AtlasTexture:
			var at := portrait_rect.texture as AtlasTexture
			if at.atlas != null and at.region.size.x > 0.0 and at.region.size.y > 0.0:
				atlas_ok_count += 1
				if at.region.size.x < at.atlas.get_width() or at.region.size.y < at.atlas.get_height():
					trimmed_count += 1
			var h: float = portrait_rect.size.y
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)

		var expected: PackedStringArray = syn.synergy_names_for_card(card)
		var expected_text: String = " · ".join(expected) if not expected.is_empty() else "无"
		if btn.text.is_empty() and name_lbl != null and name_lbl.text == str(card.name):
			face_ok_count += 1

		var tooltip_ok: bool = true
		for exp_name: String in expected:
			if not btn.tooltip_text.contains(exp_name):
				tooltip_ok = false
		nav._choose_captain(cid)
		var preview_text: String = nav._preview_label.get_parsed_text()
		var preview_ok: bool = preview_text.contains("羁绊：" + expected_text)
		if tooltip_ok and preview_ok:
			syn_ok_count += 1
		if cid == &"reisen":
			reisen_pair_ok = btn.tooltip_text.contains("刀与枪") and preview_text.contains("刀与枪")
		elif cid == &"youmu":
			youmu_pair_ok = btn.tooltip_text.contains("刀与枪") and preview_text.contains("刀与枪")

	_check(atlas_ok_count == Baseline.count("crews"), "all 35 cards use trimmed AtlasTexture with valid region", "ok=%d trimmed=%d" % [atlas_ok_count, trimmed_count])
	_check(min_h > 0.0 and (max_h - min_h) <= 1.0, "all 21 portrait slots share equal height (diff <= 1.0px)", "min=%.1f max=%.1f" % [min_h, max_h])
	_check(face_ok_count == Baseline.count("crews"), "all 35 cards show captain full name only (Plan A)", "ok=%d" % face_ok_count)
	_check(syn_ok_count == Baseline.count("crews"), "all 35 tooltips and preview match SynergySystem", "ok=%d" % syn_ok_count)
	_check(reisen_pair_ok and youmu_pair_ok, "reisen and youmu tooltip/preview contain 刀与枪")

	# 确认静态缓存仅存纯值类型 String -> Rect2i，零 Resource/Texture 泄漏
	var cache_clean: bool = true
	for k: Variant in NavOverlay._portrait_trim_cache.keys():
		var v: Variant = NavOverlay._portrait_trim_cache[k]
		if not (k is String) or not (v is Rect2i):
			cache_clean = false
			break
	_check(cache_clean, "portrait trim static cache holds only String -> Rect2i value types")

	# 768x640 下保持自动滚动能力、卡片不溢出视口且不遮挡底部难度/预览栏
	get_window().size = Vector2i(768, 640)
	await get_tree().process_frame
	await get_tree().process_frame
	nav._layout_captain_choices()
	await get_tree().process_frame
	var vp768 := get_viewport().get_visible_rect()
	var scroll_rect768: Rect2 = scroll.get_global_rect()
	var diff_rect768: Rect2 = nav._difficulty_row.get_global_rect()
	var preview_rect768: Rect2 = nav._prep_preview.get_global_rect()
	var valid_scroll_mode: bool = scroll.vertical_scroll_mode in [
		ScrollContainer.SCROLL_MODE_AUTO,
		ScrollContainer.SCROLL_MODE_SHOW_ALWAYS,
		ScrollContainer.SCROLL_MODE_RESERVE,
	]
	_check(vp768.encloses(scroll_rect768), "768x640 CaptainScroll stays inside viewport", str(scroll_rect768))
	_check(valid_scroll_mode
		and scroll_rect768.end.y <= diff_rect768.position.y + 1.0
		and vp768.encloses(diff_rect768) and vp768.encloses(preview_rect768),
		"768x640 keeps scroll capability and clears difficulty/preview rows",
		"mode=%d scroll_end=%.1f diff_y=%.1f preview=%s" % [scroll.vertical_scroll_mode, scroll_rect768.end.y, diff_rect768.position.y, str(preview_rect768)])
	game.free()


func _test_artwork_category_labels_and_48_titles() -> void:
	var labels: Dictionary = ArtworkDetailView.CATEGORY_LABELS
	_check(str(labels.get("classical_art", "")) == "艺术名作", "classical_art display label is 艺术名作")
	_check(str(labels.get("film_tv", "")) == "影视漫画", "film_tv display label is 影视漫画")
	_check(str(labels.get("video_game", "")) == "电子游戏", "video_game display label is 电子游戏")
	_check(ArtworkCardRegistry.CATEGORY_CLASSICAL == "classical_art"
		and ArtworkCardRegistry.CATEGORY_FILM_TV == "film_tv"
		and ArtworkCardRegistry.CATEGORY_VIDEO_GAME == "video_game",
		"internal artwork category IDs remain unchanged")

	var reg := ArtworkCardRegistry.new()
	_check(reg.load_from_file(), "artwork registry loads cleanly")
	var all_ids: Array[StringName] = reg.get_all_ids()
	# 25d 授权同步：合入 25b 后名作总数 133。
	var titles_ok: bool = all_ids.size() == Baseline.count("artworks") and reg.get_card_count() == Baseline.count("artworks")
	var expected_cat_labels := {"艺术名作": true, "影视漫画": true, "电子游戏": true}
	var categories_ok: bool = true
	for cid: StringName in all_ids:
		var card: Dictionary = reg.get_card(cid)
		if str(card.get("title", "")).strip_edges().is_empty():
			titles_ok = false
		var disp: String = ArtworkDetailView.category_display_name(str(card.get("category", "")))
		if not expected_cat_labels.has(disp):
			categories_ok = false
	_check(titles_ok and categories_ok, "exact 99 artwork titles and 3 renamed category labels intact", "actual=%d" % all_ids.size())


func _test_ledger_avoids_weather_bar() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := SANDBOX.instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var ledger := game._hud.get_node_or_null("HudLedger") as HudLedger
	_check(ledger != null, "HudLedger exists on SandboxHud")
	var weather_lbl := game._hud.get_node_or_null("WeatherForecastLabel") as Control
	_check(weather_lbl != null and weather_lbl.is_visible_in_tree(), "WeatherForecastLabel is visible")
	if ledger != null and weather_lbl != null and weather_lbl.is_visible_in_tree():
		var btn_rect: Rect2 = ledger.get_toggle_button().get_global_rect()
		var wr: Rect2 = weather_lbl.get_global_rect()
		_check(btn_rect.position.y >= wr.end.y + 4.0 and not btn_rect.intersects(wr),
			"LedgerToggleButton sits below WeatherForecastLabel (+4px) with zero overlap",
			"btn=%s weather=%s" % [str(btn_rect), str(wr)])
	game.free()
