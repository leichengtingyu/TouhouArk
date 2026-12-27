extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 10B 棒专项无头自检：实景方舟两幕动态封面 + 21 全员可选船长 + 真实封面立绘 + 专武中文名 + 设置页与图鉴往返。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")

var _passed := 0
var _failed := 0
var _save_path := OS.get_temp_dir().path_join("touhouark-baton10b-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
var _gallery_path := OS.get_temp_dir().path_join("touhouark-baton10b-gallery-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	var game := SANDBOX.instantiate()
	game.show_navigation = true
	game.formal_save_path = _save_path
	game.artwork_gallery_path = _gallery_path
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	await get_tree().process_frame
	await get_tree().process_frame

	var nav: CanvasLayer = game.session._navigation
	_check("boot enters Page.COVER with is_title() true",
		nav != null and nav.is_cover() and nav.is_title() and nav._page == nav.Page.COVER)
	_check("cover shows gradient curtain and hides main HUD",
		nav._curtain.visible and nav._cover_gradient.visible and is_equal_approx(nav._curtain.color.a, 0.0)
		and not game._hud.visible)
	_check("cover exposes NewVoyage, ContinueVoyage, TitleGallery, Settings and omits QuitGame in headless",
		_button(nav, "NewVoyage") != null and _button(nav, "ContinueVoyage") != null
		and _button(nav, "TitleGallery") != null and _button(nav, "Settings") != null
		and _button(nav, "QuitGame") == null)

	# 封面冻结期：主控船长已加载真实立绘纹理，隐藏红方块占位符。
	var sprite := game._view.get("_art_player_sprite") as Sprite2D
	var body_box := game._view.get("_art_player_body") as CanvasItem
	var tag_box := game._view.get("_art_player_tag") as CanvasItem
	_check("cover renders real captain sprite instead of red placeholder box",
		sprite != null and sprite.visible and sprite.texture != null
		and (body_box == null or not body_box.visible)
		and (tag_box == null or not tag_box.visible))

	# 封面冻结期：海景节点仍推进相位与流云，但模拟时间与有效步长为 0。
	var sea: Node = game.sea
	var phase_before: Vector4 = sea._phase
	var drift_before: float = sea._drift
	var elapsed_before: float = sea.elapsed
	_check("sea node runs with PROCESS_MODE_ALWAYS while sandbox is disabled",
		sea.process_mode == Node.PROCESS_MODE_ALWAYS and game.process_mode == Node.PROCESS_MODE_DISABLED
		and is_equal_approx(game.get_effective_sim_dt(0.016), 0.0))
	sea._process(0.05)
	sea._process(0.05)
	_check("cover sea advances wave phase and cloud drift without advancing sim elapsed",
		sea._phase != phase_before and sea._drift > drift_before and is_equal_approx(sea.elapsed, elapsed_before))

	# 图鉴从封面往返不丢来源页。
	_button(nav, "TitleGallery").pressed.emit()
	_check("cover opens gallery", nav.is_gallery())
	nav.get_gallery_view().get_close_button().pressed.emit()
	_check("closing gallery from cover returns to Page.COVER", nav.is_cover() and not game._hud.visible)

	# 设置页切换音效档位并返回封面（HUD 保持隐藏）。
	var old_level: int = AudioManager.level
	_button(nav, "Settings").pressed.emit()
	_check("settings button opens Page.SETTINGS with HUD hidden",
		nav.is_settings() and _button(nav, "SoundToggle") != null and not game._hud.visible)
	var sound_btn := _button(nav, "SoundToggle")
	var old_sound_text := sound_btn.text
	sound_btn.pressed.emit()
	_check("settings sound toggle cycles AudioManager.level and label",
		AudioManager.level == (old_level + 1) % 5 and sound_btn.text != old_sound_text)
	AudioManager.set_level(old_level)
	_button(nav, "SettingsBack").pressed.emit()
	_check("settings back returns to Page.COVER", nav.is_cover())

	# 进入第二幕：出航整备（21 名全员可选船长 + 船况预览中文专武名 + HUD 保持隐藏）。
	_button(nav, "NewVoyage").pressed.emit()
	await get_tree().process_frame
	_check("NewVoyage enters Act 2 Page.TITLE with gradient and HUD hidden",
		nav._page == nav.Page.TITLE and nav.is_title() and not nav.is_cover()
		and not nav._cover_gradient.visible and not game._hud.visible)
	_check("Act 2 displays all 21 playable captains in 7 columns",
		game._crew.get_registry().get_playable_captain_cards().size() == Baseline.count("crews")
		and nav._captain_options.get_child_count() == Baseline.count("crews")
		and nav._captain_options.columns == 7
		and _button(nav, "Captain_cirno") != null and _button(nav, "Captain_remilia") != null
		and _button(nav, "Captain_nitori") != null)
	var preview: RichTextLabel = nav._preview_label
	var preview_plain: String = preview.get_parsed_text()
	_check("initial preview shows Reimu info, Chinese signature weapon name and no raw English ID",
		preview_plain.contains("博丽灵梦") and preview_plain.contains("博丽阴阳玉座")
		and preview_plain.contains("博丽御水结界") and not preview_plain.contains("reimu_yinyang_altar_1x1")
		and preview_plain.contains("初始废料：20"))

	_button(nav, "Captain_sakuya").pressed.emit()
	preview_plain = preview.get_parsed_text()
	_check("switching captain updates preview to Sakuya title, Chinese weapon name and no raw ID",
		preview_plain.contains("十六夜咲夜") and preview_plain.contains("红魔馆的女仆长")
		and not preview_plain.contains("sakuya_chrono_clock_1x2") and preview_plain.contains("初始废料：20"))

	nav._choose_difficulty("hard")
	preview_plain = preview.get_parsed_text()
	_check("switching difficulty updates preview multiplier and starting scrap",
		preview_plain.contains("初始废料：18") and preview_plain.contains("0.90×"))
	nav._choose_difficulty("easy")
	preview_plain = preview.get_parsed_text()
	_check("easy difficulty updates preview starting scrap to 27",
		preview_plain.contains("初始废料：27") and preview_plain.contains("1.35×"))

	# 图鉴从第二幕往返不丢来源页。
	nav.show_gallery()
	_check("gallery opened from Page.TITLE", nav.is_gallery())
	_press_escape()
	_check("Esc exits gallery back to Page.TITLE", nav._page == nav.Page.TITLE and not nav.is_gallery())

	# 第二幕 Esc 返回第一幕封面。
	_press_escape()
	_check("Esc in Act 2 returns to Page.COVER", nav.is_cover() and not game._hud.visible)

	# 菜单来源图鉴往返，并确认进入实机时恢复 HUD。
	nav.show_menu()
	_check("system menu keeps Page.MENU open", nav._page == nav.Page.MENU and game._hud.visible)
	_button(nav, "MenuGallery").pressed.emit()
	nav.get_gallery_view().get_close_button().pressed.emit()
	_check("closing gallery from menu returns to Page.MENU", nav._page == nav.Page.MENU)
	nav.close_overlay()
	_check("close_overlay restores HUD visibility for gameplay", game._hud.visible and nav._page == nav.Page.CLOSED)

	game.free()
	for p: String in [_save_path, _gallery_path, _gallery_path + ".bak", _gallery_path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))


func _button(root: Node, node_name: String) -> Button:
	return root.find_child(node_name, true, false) as Button


func _press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	get_viewport().push_input(event)


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + label)
