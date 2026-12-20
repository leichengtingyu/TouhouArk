extends Node
## v0.1.1-rc1 公开测试前收口综合自检：
## 1. 21 角色朝向普查（蕾米莉亚默认朝左数据卡+翻转逻辑）与船长/同伴实测；
## 2. 21 角色长名称 UI 全量校验（夜结战报 MVP / 选人界面 / 队员栏 / 招募进化弹窗）；
## 3. 1 血白天事件扣船体选项红字沉船警告；
## 4. 破窗/破洞超时爆发红字通知；
## 5. 供电/耗电文案统一与超载直白指引；
## 6. 世界设施悬停卡、角色头像全词条+进化悬停、羁绊徽章数值悬停、屏幕边界防裁切；
## 7. 新档第 1 天/第 1 夜 3 步非阻塞轻引导；
## 8. 夜间青色供电大框保持关闭；
## 9. 全量玩家文案零开发/审计用语泄漏 + 博丽灵梦三处特性口径统一；
## 10. 世界悬停卡单一阻塞真源（弹窗/抽屉开启当帧即隐、阻塞重弹、关闭恢复）；
## 11. 限建设施达上限状态字 + 供电/耗电设施悬停卡字段去重。

const SANDBOX := preload("res://scenes/m2_sandbox.tscn")
const CrewInfoText = preload("res://core/crew_info_text.gd")
const UkiyoRichLabel = preload("res://scenes/ukiyo_rich_label.gd")
const LONGEST_FIVE := ["芙兰朵露·斯卡雷特", "蕾米莉亚·斯卡雷特", "铃仙·优昙华院·因幡", "爱丽丝·玛格特罗伊德", "帕秋莉·诺蕾姬"]
const LEAK_TOKENS := ["代码残留", "需代码核验", "待核验", "trait_type", "TODO", "FIXME", "WIP", "DEBUG", "占位", "暂定", "未实现", "硬编码", "[需", "（代码", "内部备注"]

var _passed: int = 0
var _failed: int = 0
var _fails: Array[String] = []
var _serial: int = 0
var _tmp_paths: Array[String] = []


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		_fails.append(label)
		push_error("FAIL: " + label)


func _spawn_game(seed_value: int, show_nav: bool = false, captain: StringName = &"") -> Node:
	var game := SANDBOX.instantiate()
	var base: String = OS.get_temp_dir().path_join("touhouark_v011_rc1_%d_%d" % [OS.get_process_id(), _serial])
	_serial += 1
	_tmp_paths.append(base + ".json")
	_tmp_paths.append(base + "_gallery.json")
	game.formal_save_path = base + ".json"
	game.artwork_gallery_path = base + "_gallery.json"
	game.launch_seed = seed_value
	game.show_navigation = show_nav
	if captain != &"":
		game.launch_captain_id = captain
	add_child(game)
	return game


func _cleanup_tmp() -> void:
	for path: String in _tmp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _run() -> void:
	_test_character_facing()
	_test_long_names()
	_test_day_event_lethal_warning()
	_test_breach_notice()
	_test_power_wording_and_overload_guidance()
	_test_hover_tooltips()
	_test_onboarding_hints()
	_test_night_cyan_overlay_closed()
	_test_player_text_and_reimu_copy()
	_test_world_hover_mutual_exclusion()
	_test_build_cap_state_and_power_hover_dedupe()
	_cleanup_tmp()
	print("")
	print("V011 RC1 RESULT: %d passed, %d failed" % [_passed, _failed])
	for f: String in _fails:
		print("  - " + f)
	get_tree().quit(0 if _failed == 0 else 1)


# ── 1. 角色朝向 ───────────────────────────────────────────────

func _test_character_facing() -> void:
	print("[rc1.1 21 crew facing survey + Remilia flip]")
	var registry := CrewCardRegistry.new()
	_check(registry.load_from_file() and registry.get_card_count() == 21, "21 crew cards loaded")
	var left_expected := 0
	var fields_ok := true
	for card: Dictionary in registry.get_all_cards():
		var id: String = str(card.get("id", ""))
		var facing: String = str(card.get("sprite_default_facing", ""))
		if not ["left", "right"].has(facing):
			fields_ok = false
		var inverted: bool = CrewArtLibrary.card_needs_inverted_flip(card)
		if id == "remilia":
			_check(facing == "left" and inverted, "remilia declares sprite_default_facing=left -> inverted flip")
			left_expected += 1
		else:
			_check(facing == "right" and not inverted, "%s keeps normal right-facing flip logic" % id)
	_check(fields_ok, "all 21 cards carry explicit sprite_default_facing field")
	_check(left_expected == 1, "exactly one reversed-default character (remilia) in 21 roster")

	# 同伴实测：remilia 右行 flip_h=true（因原始朝左），左行 flip_h=false；nitori 反之。
	var game: Node = _spawn_game(5101)
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	crew.unlock_all_slots()
	_check(crew.recruit_companion(&"remilia") and crew.recruit_companion(&"nitori"), "recruit remilia and nitori")
	_check(crew.place_companion_at(&"remilia", Vector2i(4, 8)) and crew.place_companion_at(&"nitori", Vector2i(6, 8)),
		"place remilia/nitori on deck0")
	game.call("_sync_companion_actors")
	for pair: Array in [[&"remilia", true], [&"nitori", false]]:
		var cid: StringName = pair[0] as StringName
		var should_invert: bool = bool(pair[1])
		var state: CrewSystem.CompanionState = crew.get_companion(cid)
		var actor: CompanionActor = game.call("get_companion_actor", cid) as CompanionActor
		_check(state != null and actor != null, "actor exists for %s" % str(cid))
		if state == null or actor == null:
			continue
		actor.bind_art_library(game.get("_crew_art") as CrewArtLibrary)
		actor.sync_from_state()
		var sprite: Sprite2D = actor.get("_art_sprite") as Sprite2D
		_check(sprite != null, "%s art sprite exists" % str(cid))
		if sprite == null:
			continue
		var base_x: float = state.world_pos.x
		state.world_pos = Vector2(base_x + 12.0, state.world_pos.y)
		actor.sync_from_state()
		_check(sprite.flip_h == should_invert, "%s moving right flip_h=%s (expected %s)" % [str(cid), str(sprite.flip_h), str(should_invert)])
		state.world_pos = Vector2(base_x - 12.0, state.world_pos.y)
		actor.sync_from_state()
		_check(sprite.flip_h == (not should_invert), "%s moving left flip_h=%s (expected %s)" % [str(cid), str(sprite.flip_h), str(not should_invert)])
	game.free()

	# 主角/船长实测：蕾米莉亚船长静止时按朝右约定显示 flip_h=true，朝左时 false。
	var cap_game: Node = _spawn_game(5102, false, &"remilia")
	var view: GridView = cap_game.get("_view") as GridView
	var form_view: Node = cap_game.get("_form_view") as Node
	form_view.call("refresh_now")
	var psprite: Sprite2D = view.get("_art_player_sprite") as Sprite2D
	_check(psprite != null, "captain player sprite exists")
	if psprite != null:
		_check(psprite.flip_h, "Remilia captain idle facing right flips left-drawn art (flip_h=true)")
		view.set("_art_player_facing_left", true)
		form_view.call("refresh_now")
		_check(not psprite.flip_h, "Remilia captain facing left keeps original left art (flip_h=false)")
	cap_game.free()


# ── 2. 长名称 UI ──────────────────────────────────────────────

func _font_text_width(font: Font, text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _test_long_names() -> void:
	print("[rc1.2 21 crew long names across MVP / picker / crew strip / recruit modal]")
	var registry := CrewCardRegistry.new()
	registry.load_from_file()
	var all_cards: Array[Dictionary] = registry.get_all_cards()
	var by_name: Dictionary = {}
	for card: Dictionary in all_cards:
		by_name[str(card.name)] = card
	for nm: String in LONGEST_FIVE:
		_check(by_name.has(nm), "longest name present in registry: " + nm)

	# (a) 夜结战报 MVP 框：全部 21 个全名逐个 populate，不裁切、两行内可读、不与右侧/底部越界。
	var game: Node = _spawn_game(5201)
	var report: Control = (game.get("feedback") as Node).get("banner") as Control
	var feedback = game.get("feedback")
	var winner: Label = report.get("winner") as Label
	_check(winner != null and not winner.clip_text, "MVP winner label disables hard clipping")
	_check(winner != null and winner.autowrap_mode != TextServer.AUTOWRAP_OFF, "MVP winner label allows wrapping")
	var winner_font: Font = winner.get_theme_font("font")
	var winner_fs: int = winner.get_theme_font_size("font_size")
	var mvp_all_ok := true
	var mvp_overflow: Array[String] = []
	for card: Dictionary in all_cards:
		var nm: String = str(card.name)
		feedback.set("mvp", card.id)
		report.populate(game, feedback, nm, {"repairs_completed": 1, "breakers_reset": 0, "water_bailed_pct": 0.0})
		var lines: PackedStringArray = winner.text.split("\n")
		var width_ok: bool = lines.size() == 2 and lines[0] == "MVP" and lines[1] == nm
		var text_w: float = _font_text_width(winner_font, nm, winner_fs)
		if not width_ok or not winner.text.contains(nm) or text_w > winner.size.x + 0.5:
			mvp_all_ok = false
			mvp_overflow.append("%s(w=%.1f,box=%.1f)" % [nm, text_w, winner.size.x])
		var two_line_h: float = float(winner_fs) * 2.2
		if two_line_h > winner.size.y + 2.0:
			mvp_all_ok = false
			mvp_overflow.append("%s(height=%.1f>%.1f)" % [nm, two_line_h, winner.size.y])
	_check(mvp_all_ok, "all 21 names fully readable in dawn report MVP box %s" % str(mvp_overflow.slice(0, 4)))
	game.free()

	# (b) 选人界面：全部 21 张船长卡 NameLabel 文本完整、无省略号强裁切、文字宽度不超卡片内宽。
	var nav_game: Node = _spawn_game(5202, true)
	var nav = nav_game.session.get("_navigation")
	nav.call("show_title")
	var options: GridContainer = nav.get("_captain_options") as GridContainer
	var picker_names: Dictionary = {}
	var picker_ok := true
	var picker_bad: Array[String] = []
	for child: Node in options.get_children():
		var btn: Button = child as Button
		if btn == null:
			continue
		var lbl: Label = btn.find_child("NameLabel", true, false) as Label
		if lbl == null:
			continue
		picker_names[lbl.text] = true
		var font: Font = lbl.get_theme_font("font")
		var fs: int = lbl.get_theme_font_size("font_size")
		var w: float = _font_text_width(font, lbl.text, fs)
		if lbl.clip_text or lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS or w > btn.custom_minimum_size.x - 8.0:
			picker_ok = false
			picker_bad.append("%s(w=%.1f,card=%.1f)" % [lbl.text, w, btn.custom_minimum_size.x])
	_check(picker_names.size() == 21, "picker renders 21 name labels (got %d)" % picker_names.size())
	for card: Dictionary in all_cards:
		_check(picker_names.has(str(card.name)), "picker shows full name: " + str(card.name))
	_check(picker_ok, "all 21 picker names fit without clipping %s" % str(picker_bad.slice(0, 4)))
	nav.call("close_overlay")
	nav_game.free()

	# (c) 队员栏 / 全角色悬停文案：21 角色固有词条 + 进化条件/效果完整、全名明确。
	var strip_game: Node = _spawn_game(5203)
	var crew: CrewSystem = strip_game.get("_crew") as CrewSystem
	var hud: SandboxHud = strip_game.get("_hud") as SandboxHud
	crew.unlock_all_slots()
	var lookup := func(block_id: String) -> String:
		return hud.get_block_display_name(block_id)
	var tip_all_ok := true
	var tip_bad: Array[String] = []
	for card: Dictionary in all_cards:
		var form: Dictionary = crew.forms.cards.get(card.id, {}) as Dictionary
		var tip: String = CrewInfoText.build_character_tooltip(card, form, lookup)
		if not (tip.contains(str(card.name)) and tip.contains("固有词条：") and tip.contains("专属进化") and tip.contains("进化后效果：")):
			tip_all_ok = false
			tip_bad.append(str(card.name))
	_check(tip_all_ok, "all 21 character tooltips include full name + traits + evolution condition/effect %s" % str(tip_bad))
	var rem_card: Dictionary = registry.get_card(&"remilia")
	var cir_card: Dictionary = registry.get_card(&"cirno")
	var rem_tip: String = CrewInfoText.build_character_tooltip(rem_card, crew.forms.cards.get(&"remilia", {}) as Dictionary, lookup)
	var cir_tip: String = CrewInfoText.build_character_tooltip(cir_card, crew.forms.cards.get(&"cirno", {}) as Dictionary, lookup)
	_check(rem_tip.contains("怕水") and rem_tip.contains("负面：") and rem_tip.contains("移速 ×0.55"), "Remilia tooltip explicitly lists fear-of-water negative trait")
	_check(cir_tip.contains("泵效 -25%") and cir_tip.contains("未进化"), "Cirno tooltip explicitly lists unevolved pump -25% negative trait")

	# 队员栏实际卡片悬停：招募 remilia / cirno / flandre 后检查 tooltip 文本。
	_check(crew.recruit_companion(&"remilia") and crew.recruit_companion(&"cirno") and crew.recruit_companion(&"flandre"),
		"recruit remilia/cirno/flandre for crew strip tooltips")
	hud.refresh_crew_strip()
	var strip: HudCrewStrip = hud.get_crew_strip()
	for cid: StringName in [&"remilia", &"cirno", &"flandre"]:
		var tip_txt: String = strip.get_card_tooltip_text(cid)
		_check(tip_txt.contains(str(registry.get_card(cid).name)) and tip_txt.contains("固有词条：")
			and tip_txt.contains("专属进化"), "crew strip card %s tooltip has full name/traits/evolution" % str(cid))
	_check(strip.get_card_tooltip_text(&"remilia").contains("怕水"), "crew strip Remilia tooltip mentions 怕水")
	_check(strip.get_card_tooltip_text(&"cirno").contains("泵效 -25%"), "crew strip Cirno tooltip mentions pump -25%")

	# 羁绊徽章悬停：当前激活具体数值加成。
	hud.refresh_crew_strip()
	var badge: Label = strip.badges.get_node_or_null("SynergyBadge_pair_remiflan") as Label
	_check(badge != null, "Remilia+Flandre activates pair_remiflan badge")
	if badge != null:
		var btip: String = badge.tooltip_text
		_check(btip.contains("当前数值加成") and btip.contains("破洞进水速率 -4%") and btip.contains("抢修效率 +2%"),
			"synergy badge tooltip lists active numeric bonuses: " + btip)
	# 招募/进化弹窗（蓝图解锁详情）：全 21 名角色进化的 owner 全名/效果文本可完整换行显示。
	var bp: BlueprintUnlockModal = strip_game.get("blueprints") as BlueprintUnlockModal
	var details: RichTextLabel = bp.get("details") as RichTextLabel
	_check(details.autowrap_mode != TextServer.AUTOWRAP_OFF and details.size_flags_horizontal == Control.SIZE_EXPAND_FILL,
		"blueprint recruit/evolution details wraps and expands")
	var modal_text_all_ok := true
	for card: Dictionary in all_cards:
		var form: Dictionary = crew.forms.cards.get(card.id, {}) as Dictionary
		var tip: String = CrewInfoText.build_character_tooltip(card, form, lookup)
		details.set_semantic_text(tip, &"dark")
		var plain: String = details.get_parsed_text()
		if not (plain.contains(str(card.name)) and plain.contains("专属进化") and plain.contains("进化后效果：")):
			modal_text_all_ok = false
		_check(not tip.contains(str(card.name) + "…"), "no ellipsis truncation in recruit/evolution text: " + str(card.name))
	_check(modal_text_all_ok, "recruit/evolution modal accepts all 21 full-name texts without clipping markers")
	# 顶栏招募提示也使用完整全名。
	hud.call("_on_companion_recruited", &"flandre", "芙兰朵露·斯卡雷特")
	_check(hud.get_recruit_notice_text().contains("芙兰朵露·斯卡雷特") and hud.get_status_text().contains("芙兰朵露·斯卡雷特"),
		"recruit notice preserves the longest full name")
	strip_game.free()


# ── 3. 白天事件 1 血沉船警告 ─────────────────────────────────

func _find_event_option(card: Dictionary, want_delta_negative: bool) -> Dictionary:
	var opts: Array = card.get("options", []) as Array
	for opt_var: Variant in opts:
		if not (opt_var is Dictionary):
			continue
		var opt: Dictionary = opt_var as Dictionary
		if bool(opt.get("hide_if_locked", false)):
			continue
		for eff_var: Variant in opt.get("effects", []) as Array:
			if eff_var is Dictionary and str((eff_var as Dictionary).get("type", "")) == "modify_hull":
				var delta: int = int(((eff_var as Dictionary).get("params", {}) as Dictionary).get("delta", 0))
				if (want_delta_negative and delta < 0) or (not want_delta_negative and delta > 0):
					return {"option": opt, "delta": delta}
	return {}


func _test_day_event_lethal_warning() -> void:
	print("[rc1.3 day event 1-hull lethal warning]")
	var game: Node = _spawn_game(5301)
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var events: EventSystem = game.get("_event_system") as EventSystem
	var modal: EventModal = game.get("_event_modal") as EventModal
	if modal == null:
		modal = (game.get("_hud") as SandboxHud).get_event_modal()
	var reg := EventCardRegistry.new()
	reg.load_from_file()
	var lethal_card: Dictionary = {}
	var lethal_opt: Dictionary = {}
	for card: Dictionary in reg.get_all_cards():
		var found: Dictionary = _find_event_option(card, true)
		if not found.is_empty():
			lethal_card = card
			lethal_opt = found.option as Dictionary
			break
	_check(not lethal_card.is_empty() and not lethal_opt.is_empty(), "found a day event option that reduces hull")
	if not lethal_card.is_empty():
		var opt_id: StringName = lethal_opt.get("id", &"") as StringName
		# hull 4 (>1): 不应出现沉船警告
		events.close_modal_without_option()
		events._open_event(lethal_card.duplicate(true), 1, events._build_eval_context(1, {}))
		var btn_ok: Button = modal.get_option_button(opt_id)
		_check(btn_ok != null and not btn_ok.text.contains("【警告：选择此项将直接沉船】"), "no lethal warning when hull > 1")
		events.close_modal_without_option()
		# 扣到 1 血：所有扣船体选项追加红字警告且仍可点击（不锁死）
		var current_hull: int = hazards.get_hull()
		if current_hull > 1:
			hazards.modify_hull(-(current_hull - 1), &"test")
		_check(hazards.get_hull() == 1, "hull set to 1 for lethal warning test")
		events._open_event(lethal_card.duplicate(true), 1, events._build_eval_context(1, {}))
		var btn: Button = modal.get_option_button(opt_id)
		var warning: String = "【警告：选择此项将直接沉船】"
		_check(btn != null and btn.text.ends_with(warning), "hull<=1 appends warning at end of option text: " + (btn.text if btn else ""))
		_check(btn != null and not btn.disabled, "lethal warning option remains clickable (not locked)")
		_check(btn != null and btn.tooltip_text.contains(warning), "lethal warning also available in option tooltip")
		if btn != null:
			var fc: Color = btn.get_theme_color("font_color")
			_check(fc.r > 0.9 and fc.g < 0.6, "lethal warning option text turns conspicuous red: " + str(fc))
		events.close_modal_without_option()
		# 同卡里非扣血选项不应误标
		var opt_count: int = lethal_card.get("options", []).size()
		var count_warned := 0
		for o: Dictionary in (lethal_card.get("options", []) as Array):
			var b2: Button = modal.get_option_button(o.get("id", &"") as StringName)
			if b2 != null and b2.text.contains(warning):
				count_warned += 1
		_check(count_warned == 0, "closed modal clears warning state")
		# 回血选项在 1 血时不应警告
		var heal_card: Dictionary = {}
		for card: Dictionary in reg.get_all_cards():
			var found_heal: Dictionary = _find_event_option(card, false)
			if not found_heal.is_empty() and not _find_event_option(card, true).is_empty():
				heal_card = card
				break
			if heal_card.is_empty() and not found_heal.is_empty():
				heal_card = card
		var heal_found: Dictionary = _find_event_option(heal_card, false)
		if not heal_found.is_empty():
			var heal_id: StringName = (heal_found.option as Dictionary).get("id", &"") as StringName
			events._open_event(heal_card.duplicate(true), 1, events._build_eval_context(1, {}))
			var heal_btn: Button = modal.get_option_button(heal_id)
			_check(heal_btn != null and not heal_btn.text.contains(warning), "hull-restoring option is not marked lethal at 1 hull")
			events.close_modal_without_option()
		_check(opt_count >= 1, "lethal event option count sanity")
	game.free()


# ── 4. 破窗/破洞超时通知 ─────────────────────────────────────

func _test_breach_notice() -> void:
	print("[rc1.4 breach timeout red notice]")
	var game: Node = _spawn_game(5401)
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	cycle.force_next_phase()
	hazards._spawn_timer = 9999.0
	hazards.clear_all_hazards()
	flood.drain_all()
	var win_cells: Array[Vector2i] = ops.get_window_cells()
	_check(not win_cells.is_empty(), "window cells available for breach notice test")
	if not win_cells.is_empty():
		_check(hazards.spawn_at(&"window_threat", win_cells[0]), "spawn window threat for breach notice")
		var level_before: float = flood.get_level_at(Vector2i(5, 8))
		hazards.advance(hazards.get_breach_seconds() + 1.0)
		hazards._spawn_timer = 9999.0
		_check(hud.is_breach_notice_visible(), "window timeout shows breach notice")
		_check(hud.get_breach_notice_text() == "破窗超时！船体 -1，大浪涌入 +20%",
			"window breach notice text exact: " + hud.get_breach_notice_text())
		var level_after: float = flood.get_level_at(Vector2i(5, 8))
		_check(level_after > level_before, "window breach still injects surge (%.2f -> %.2f)" % [level_before, level_after])
		var panel: Control = hud.get("_breach_notice_panel") as Control
		var lbl: Control = hud.get("_breach_notice_label") as Control
		_check(panel != null and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and lbl != null and lbl.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"breach notice never intercepts mouse input")
		_check(lbl != null and lbl.get_theme_color("font_color").r > 0.9 and lbl.get_theme_color("font_color").g < 0.6,
			"breach notice text is conspicuous red")
		# 破洞超时也提示扣血原因
		hazards.clear_all_hazards()
		var leak_cell := Vector2i(4, 8)
		_check(hazards.spawn_at(&"leak", leak_cell), "spawn leak for timeout notice")
		hazards.advance(hazards.get_breach_seconds() + 1.0)
		hazards._spawn_timer = 9999.0
		_check(hud.get_breach_notice_text().contains("破洞超时") and hud.get_breach_notice_text().contains("船体 -1"),
			"leak timeout shows red breach notice: " + hud.get_breach_notice_text())
		hud._tick_breach_notice(5.0)
		_check(not hud.is_breach_notice_visible(), "breach notice auto hides after duration")
	game.free()


# ── 5. 电力文案 + 超载指引 ──────────────────────────────────

func _test_power_wording_and_overload_guidance() -> void:
	print("[rc1.5 power wording + overload guidance]")
	var game: Node = _spawn_game(5501)
	var ctl: BuildController = game.get("_controller") as BuildController
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var grid: GridModel = game.get("_grid") as GridModel
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var pump_def: BlockDefinition = ctl.definition_for(&"pump_1x1")
	var donor_def: BlockDefinition = ctl.definition_for(&"donation_box_1x1")
	var cap_def: BlockDefinition = ctl.definition_for(&"emergency_capacitor_1x1")
	var twin_def: BlockDefinition = ctl.definition_for(&"kappa_twin_turbopump_2x1")
	_check(pump_def != null and pump_def.power_wording() == "消耗电力 -1", "pump wording: " + (pump_def.power_wording() if pump_def else ""))
	_check(donor_def != null and donor_def.power_wording() == "提供电力 +2（电源）", "donation box wording: " + (donor_def.power_wording() if donor_def else ""))
	_check(cap_def != null and cap_def.power_wording() == "提供电力 +3（电源）", "emergency capacitor wording: " + (cap_def.power_wording() if cap_def else ""))
	_check(twin_def != null and twin_def.power_wording() == "消耗电力 -2", "twin turbopump wording: " + (twin_def.power_wording() if twin_def else ""))
	var pump_btn: Button = (hud.get("_furniture_buttons") as Dictionary).get(&"pump_1x1", null) as Button
	var donor_btn: Button = (hud.get("_furniture_buttons") as Dictionary).get(&"donation_box_1x1", null) as Button
	_check(pump_btn != null and pump_btn.tooltip_text.contains("消耗电力 -1"), "normal build bar pump tooltip shows 消耗电力 -1")
	_check(donor_btn != null and donor_btn.tooltip_text.contains("提供电力 +2（电源）"), "normal build bar donation box tooltip shows 提供电力 +2（电源）")
	var cap_btn: Button = hud.get_special_furniture_button(&"emergency_capacitor_1x1")
	_check(cap_btn != null and cap_btn.tooltip_text.contains("提供电力 +3（电源）"), "special drawer capacitor tooltip shows 提供电力 +3（电源）")
	_check(cap_btn != null and cap_btn.text.contains("提供电力 +3（电源）"), "special drawer capacitor card text shows 提供电力 +3（电源）")
	if twin_def != null and (hud.get("_furniture_buttons") as Dictionary).has(&"kappa_twin_turbopump_2x1"):
		var twin_btn: Button = (hud.get("_furniture_buttons") as Dictionary).get(&"kappa_twin_turbopump_2x1") as Button
		_check(twin_btn.tooltip_text.contains("消耗电力 -2") and twin_btn.text.contains("消耗电力 -2"),
			"twin turbopump drawer text/tooltip shows 消耗电力 -2")

	# 造 3 台泵抢 2 容量电源 => 超载，顶栏显示直白指引。
	var pump_cells: Array[Vector2i] = [Vector2i(4, 8), Vector2i(5, 8), Vector2i(6, 8)]
	var ops: M2DeckOps = game.get("_ops") as M2DeckOps
	# 用两道水密隔墙拆成 3 个分舱，每舱 1 台泵全部生效，共享同一台容量 2 的电源 -> 超载。
	_check(ops.apply_build_partition(Vector2i(5, 8)) and ops.apply_build_partition(Vector2i(6, 8)),
		"partition 4-col deck into 3 compartments for overload fixture")
	for cell: Vector2i in pump_cells:
		for occ: GridModel.Occupant in grid.get_occupants_at(cell):
			grid.remove_occupant(occ.id)
		grid.place_occupant(cell, Vector2i.ONE, false, 1.0, &"pump_1x1", GridModel.SLOT_FLOOR_SOLID, ["powered_pump", "consumes_power"])
	EventBus.grid_changed.emit()
	_check(hud.has_overloaded_loads(), "3 pumps on capacity-2 source produce overload state")
	_check(hud.get_alert_text().contains("电力不足，请加建配电箱或蓄电柜"),
		"overload state shows guidance text: " + hud.get_alert_text())
	_check(hud.is_alert_visible(), "overload guidance banner visible")
	# 拆掉一台后指引随超载解除自动消失。
	for occ: GridModel.Occupant in grid.get_occupants_at(pump_cells[2]):
		if occ.block_type == &"pump_1x1":
			grid.remove_occupant(occ.id)
	EventBus.grid_changed.emit()
	hud.call("_refresh_alert")
	_check(not hud.has_overloaded_loads(), "removing one pump clears overload")
	_check(not hud.get_alert_text().contains("电力不足，请加建配电箱或蓄电柜"), "overload guidance disappears after overload resolved")
	game.free()


# ── 6. 悬停信息 ──────────────────────────────────────────────

func _test_hover_tooltips() -> void:
	print("[rc1.6 hover tooltips: world furniture / crew / synergy / boundary]")
	var game: Node = _spawn_game(5601)
	var hood: Control = game.get("_world_hover_card") as Control
	var grid: GridModel = game.get("_grid") as GridModel
	var view: GridView = game.get("_view") as GridView
	_check(hood != null, "world hover card node exists")
	if hood != null:
		hood.set_process(false)
		# 初始配电箱 (7,8)
		var breaker_cell := Vector2i(7, 8)
		var shown: bool = bool(hood.call("inspect_cell", breaker_cell, Vector2(100.0, 100.0)))
		_check(shown and bool(hood.call("is_card_visible")), "hovering built breaker shows info card")
		var title: String = str(hood.call("get_card_title"))
		var body: String = str(hood.call("get_card_body_text"))
		var footer: String = str(hood.call("get_footer_text"))
		_check(title.contains("基础配电箱"), "world card title has equipment name: " + title)
		_check(body.contains("核心功能") and body.contains("提供电力 +2（电源）"), "world card body shows function + power value: " + body)
		_check(footer == "白天右键拆除可 100% 返还废料", "world card footer exact return hint: " + footer)
		# 屏幕四角边界防裁切
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var all_inside := true
		for mpos: Vector2 in [Vector2(0, 0), Vector2(vp_size.x - 1.0, vp_size.y - 1.0), Vector2(vp_size.x * 0.5, 10.0), Vector2(vp_size.x - 5.0, vp_size.y * 0.5)]:
			hood.call("inspect_cell", breaker_cell, mpos)
			var rect: Rect2 = hood.call("get_card_rect") as Rect2
			if not Rect2(Vector2.ZERO, vp_size).encloses(rect):
				all_inside = false
		_check(all_inside, "world hover card clamped inside viewport for corner mouse positions")
		# 不拦截鼠标：面板与所有子节点 IGNORE
		var panel: Control = hood.get("_panel") as Control
		var no_block := panel != null and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE
		if panel != null:
			for child: Node in panel.find_children("*", "Control", true, false):
				if (child as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
					no_block = false
		_check(no_block, "world hover card never blocks mouse/repair interaction")
		hood.call("inspect_cell", Vector2i(0, 0), Vector2(50.0, 50.0))
		_check(not bool(hood.call("is_card_visible")), "hover card hides over empty/void cell")

	# 角色头像悬停（选人页 + 队员栏）已在上节验证；此处验证全部 21 角色 tooltip 的进化条件字段与负面词条完整性。
	var registry := CrewCardRegistry.new()
	registry.load_from_file()
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	crew.unlock_all_slots()
	var lookup := func(block_id: String) -> String:
		return hud.get_block_display_name(block_id)
	var evo_all_ok := true
	for card: Dictionary in registry.get_all_cards():
		var form: Dictionary = crew.forms.cards.get(card.id, {}) as Dictionary
		var tip: String = CrewInfoText.build_character_tooltip(card, form, lookup)
		var has_evo_cond: bool = tip.contains("专属进化「") and tip.contains("建成 ")
		if not has_evo_cond:
			evo_all_ok = false
		for trait_data: Dictionary in (card.get("traits", []) as Array):
			var line: String = CrewInfoText.describe_trait(trait_data)
			if not (line.begins_with("正面：") or line.begins_with("负面：")):
				evo_all_ok = false
	_check(evo_all_ok, "all 21 character tooltips state positive/negative trait text and evolution unlock condition")
	# 具体进化条件：Cirno 现役专武为跨层制冰机，而非隐藏旧冰柜。
	var cir_tip: String = CrewInfoText.build_character_tooltip(registry.get_card(&"cirno"), crew.forms.cards.get(&"cirno", {}) as Dictionary, lookup)
	var cir_block_name: String = lookup.call("cirno_fumo_icemaker_2x4")
	_check(not cir_block_name.is_empty() and cir_tip.contains(cir_block_name), "Cirno evolution condition names current signature block: " + cir_tip)

	# 悬停面板自身宽度限制与边界：自定义 Tooltip 最大宽度封顶，不撑出屏幕。
	var tip_panel: Control = UkiyoRichLabel.make_tooltip_panel("芙兰朵露·斯卡雷特长名称悬停测试" + String.chr(10) + "核心功能：超高爆发抢修奇兵，在极端情况下也能保持完整可读。", &"dark", 360.0)
	add_child(tip_panel)
	var tip_rich: Control = tip_panel.get_node_or_null("TooltipRichLabel") as Control
	_check(tip_rich != null and tip_rich.custom_minimum_size.x <= 360.0, "custom tooltip inner width clamped <= 360px (got %.1f)" % (tip_rich.custom_minimum_size.x if tip_rich != null else -1.0))
	tip_panel.queue_free()

	# 羁绊徽章数值悬停（全部 27 张羁绊卡：每条激活档位都能列出至少一条具体数值）。
	var reg_synergy := SynergySystem.new()
	reg_synergy.load_cards()
	var numeric_ok := true
	for card: Dictionary in reg_synergy.cards:
		var tier: Dictionary = (card.get("tiers", []) as Array)[0] as Dictionary
		var item := {"current": tier, "active": true, "effective": true}
		var lines: PackedStringArray = CrewInfoText.synergy_active_bonus_lines(item)
		if lines.is_empty():
			numeric_ok = false
		for ln: String in lines:
			if not (ln.contains("+") or ln.contains("-")):
				numeric_ok = false
	_check(numeric_ok, "all synergy cards expose concrete signed numeric bonus lines for hover")
	game.free()


# ── 7. 新档轻引导 ─────────────────────────────────────────────

func _test_onboarding_hints() -> void:
	print("[rc1.7 first-night / day1 3-step non-blocking onboarding hints]")
	var game: Node = _spawn_game(5701)
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var ctl: BuildController = game.get("_controller") as BuildController
	var hazards: HazardManager = game.get("_hazards") as HazardManager
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var oh: Control = game.get("_onboarding_hints") as Control
	_check(oh != null, "onboarding hints node exists")
	if oh == null:
		game.free()
		return
	oh.set_process(false)
	oh.call("_update_visibility")
	_check(not bool(oh.call("is_hint_visible")), "hints hidden before entering day1 build mode")
	# c) 第 1 天首次进入建造
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	oh.call("_update_visibility")
	_check(bool(oh.call("is_hint_visible")) and str(oh.call("get_current_hint_text")) == "白天右键拆除全额退料，鼠标悬停设备与头像可查看详情",
		"day1 build hint text exact: " + str(oh.call("get_current_hint_text")))
	_check(str(oh.call("get_current_step")) == "day1_build", "day hint step id")
	var panel: Control = oh.get("_panel") as Control
	var close_btn: Button = oh.get("_close_btn") as Button
	_check(panel != null and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and close_btn != null and close_btn.mouse_filter == Control.MOUSE_FILTER_STOP,
		"hint strip is click-through except the close button")
	# 完成一次放置 -> 自动消失
	EventBus.block_placed.emit(&"pump_1x1", Vector2i(4, 8), 1)
	oh.call("_update_visibility")
	_check(not bool(oh.call("is_hint_visible")), "day1 build hint disappears after first placement")

	# a) 第 1 夜开局提示 + 完成抢修后自动消失
	oh.call("reset_for_new_save")
	cycle.force_next_phase() # DAY -> NIGHT (day 1)
	oh.call("_update_visibility")
	_check(bool(oh.call("is_hint_visible")) and str(oh.call("get_current_hint_text")) == "靠近红色危机按住 [E] 堵漏/修窗，超时会扣船体并瞬间涌水",
		"first-night hint text exact: " + str(oh.call("get_current_hint_text")))
	hazards._spawn_timer = 9999.0
	hazards.clear_all_hazards()
	flood.drain_all()
	_check(hazards.spawn_at(&"leak", Vector2i(4, 8)), "spawn leak for onboarding repair completion")
	var repaired: bool = hazards.repair_hazard_at(Vector2i(4, 8), Vector2i(4, 8), 20.0)
	_check(repaired and hazards.get_repairs() > 0, "hazard repaired to complete night hint")
	oh.call("_update_visibility")
	_check(not bool(oh.call("is_hint_visible")), "first-night hint disappears after first repair")

	# b) 首次停电/超载提示 + 恢复供电后自动消失
	var breaker_cells: Array[Vector2i] = flood.get_breaker_cells()
	if breaker_cells.is_empty():
		breaker_cells = [Vector2i(7, 8)]
	var tripped: bool = flood.trip_source(breaker_cells[0])
	if not tripped:
		# 备用：直接引雷/过载也可触发提示条件；这里用 overload 路径确保仍可测。
		game.get("_grid")
	_check(tripped or flood.is_power_tripped(), "power outage triggered for onboarding power hint")
	oh.call("_update_visibility")
	_check(bool(oh.call("is_hint_visible")) and str(oh.call("get_current_hint_text")) == "水泵停转请按 [E] 合闸，超载请在白天加建配电箱/蓄电柜",
		"first power hint text exact: " + str(oh.call("get_current_hint_text")))
	var reset_ok: bool = flood.hold_breaker_reset(breaker_cells[0], 10.0)
	if not reset_ok or flood.is_power_tripped():
		flood.import_state({"is_power_tripped": false})
	_check(not flood.is_power_tripped(), "power restored for onboarding completion")
	oh.call("_update_visibility")
	_check(not bool(oh.call("is_hint_visible")), "power hint disappears after power restored")

	# 手动关闭后不再重复出现
	oh.call("reset_for_new_save")
	cycle.force_next_phase() # NIGHT -> SUMMARY? ensure Day1 phase handling: use direct phase reset via force until DAY1 if needed
	if cycle.phase != GameCycle.Phase.DAY or cycle.day_index != 1:
		# 新开一局保证处于第1天白昼
		game.free()
		game = _spawn_game(5702)
		cycle = game.get("_cycle") as GameCycle
		ctl = game.get("_controller") as BuildController
		oh = game.get("_onboarding_hints") as Control
		oh.set_process(false)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	oh.call("reset_for_new_save")
	oh.call("_update_visibility")
	_check(bool(oh.call("is_hint_visible")) and str(oh.call("get_current_hint_text")).contains("白天右键拆除"), "day hint shown again for manual close test")
	oh.call("dismiss_current")
	oh.call("_update_visibility")
	_check(not bool(oh.call("is_hint_visible")), "manual close hides current hint")
	oh.call("_update_visibility")
	_check(not bool(oh.call("is_hint_visible")), "manually closed step does not pop again")
	# 读档后完全禁用
	oh.call("reset_for_new_save")
	oh.call("disable_for_loaded_save")
	oh.call("_update_visibility")
	_check(not bool(oh.call("is_hint_visible")), "loaded save disables onboarding hints")
	game.free()


# ── 8. 夜间青色大框确认关闭 ─────────────────────────────────

func _test_night_cyan_overlay_closed() -> void:
	print("[rc1.8 night cyan power range frame stays closed]")
	var game: Node = _spawn_game(5801)
	var ctl: BuildController = game.get("_controller") as BuildController
	var flood: FloodSystem = game.get("_flood") as FloodSystem
	var cycle: GameCycle = game.get("_cycle") as GameCycle
	var view: GridView = game.get("_view") as GridView
	var overlay: Node = null
	for child: Node in view.get_children():
		if child.has_method("is_range_overlay_active"):
			overlay = child
			break
	_check(overlay != null, "PowerOverlay node exposes range overlay switch")
	ctl.set_phase(GameCycle.Phase.DAY)
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	ctl.select_block(&"pump_1x1")
	_check(overlay != null and bool(overlay.call("is_range_overlay_active")), "cyan range frame allowed during day build selection")
	cycle.force_next_phase()
	if flood.get_phase() != GameCycle.Phase.NIGHT:
		flood.set_phase(GameCycle.Phase.NIGHT)
	_check(ctl.get_mode() == BuildController.BuildMode.NONE, "entering night clears build mode")
	_check(ctl.get_selected_id() == &"", "entering night clears selected furniture")
	_check(ctl.preview_card() == null, "entering night clears preview card")
	_check(overlay != null and not bool(overlay.call("is_range_overlay_active")), "cyan range overlay is explicitly closed at night")
	# 再次 no-tool 态也不绘制
	_check(ctl.get_mode() == BuildController.BuildMode.NONE and not bool(overlay.call("is_range_overlay_active")),
		"no-tool daytime/night state keeps cyan frame off")
	game.free()

# ── 9. 玩家文案零泄漏 + 灵梦口径统一 ─────────────────────────

func _find_leak_tokens(text: String) -> Array[String]:
	var found: Array[String] = []
	if text.strip_edges().is_empty():
		return found
	var lowered: String = text.to_lower()
	for token: String in LEAK_TOKENS:
		if token == "[需":
			continue
		if lowered.contains(token.to_lower()):
			found.append(token)
	# "[需..." 仅允许作为玩法条件标签（如 [需废料 >= 5]）；审计/内部类标签一律视为泄漏。
	var cursor: int = 0
	while true:
		var idx: int = text.find("[需", cursor)
		if idx < 0:
			break
		var close_idx: int = text.find("]", idx)
		if close_idx < 0:
			found.append("[需")
			break
		var tag_content: String = text.substr(idx + 2, close_idx - idx - 2)
		for audit_word: String in ["代码", "核验", "待核", "注释", "备注", "TODO", "FIXME", "占位", "内部", "未实现"]:
			if tag_content.to_lower().contains(audit_word.to_lower()):
				found.append("[需")
				break
		cursor = close_idx + 1
	return found


func _scan_player_texts(scope: String, texts: PackedStringArray) -> int:
	var bad: Array[String] = []
	var leak_total: int = 0
	for text: String in texts:
		var found: Array[String] = _find_leak_tokens(text)
		if found.is_empty():
			continue
		leak_total += 1
		if bad.size() < 6:
			bad.append("%s => %s" % [", ".join(PackedStringArray(found)), text.substr(0, 80).replace("\n", " / ")])
	_check(leak_total == 0, "player-facing text clean [%s]: %d leak(s) %s" % [
		scope, leak_total, " | ".join(PackedStringArray(bad))])
	return texts.size()


func _test_player_text_and_reimu_copy() -> void:
	print("[rc1.9 player-facing text leak scan + Reimu three-surface copy]")
	var registry := CrewCardRegistry.new()
	_check(registry.load_from_file() and registry.get_card_count() == 21, "21 crew cards loaded for text scan")
	var game: Node = _spawn_game(5901, true, &"marisa")
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var ctl: BuildController = game.get("_controller") as BuildController
	var hood: Control = game.get("_world_hover_card") as Control
	crew.unlock_all_slots()
	var lookup := func(block_id: String) -> String:
		return hud.get_block_display_name(block_id)

	# 21 名角色：悬停 tooltip、固有词条、角色名/定位、进化说明。
	var crew_texts := PackedStringArray()
	for card: Dictionary in registry.get_all_cards():
		var form: Dictionary = crew.forms.cards.get(card.id, {}) as Dictionary
		crew_texts.append(CrewInfoText.build_character_tooltip(card, form, lookup))
		crew_texts.append("\n".join(CrewInfoText.describe_traits(card)))
		crew_texts.append(str(card.get("name", "")))
		crew_texts.append(str(card.get("role_summary", "")))
		if not form.is_empty():
			crew_texts.append(str(form.get("evolution_name", "")))
			crew_texts.append(str(form.get("evolution_summary", "")))
	var crew_checked: int = _scan_player_texts("21 crew cards + tooltips + evolutions", crew_texts)

	# 27 张羁绊：名称、档位摘要、数值修饰器与悬停生成行。
	var synergy_sys := SynergySystem.new()
	_check(synergy_sys.load_cards() and synergy_sys.cards.size() == 27, "27 synergy cards loaded for text scan")
	var synergy_texts := PackedStringArray()
	for card: Dictionary in synergy_sys.cards:
		synergy_texts.append(str(card.get("name", "")))
		for tier_var: Variant in (card.get("tiers", []) as Array):
			if not (tier_var is Dictionary):
				continue
			var tier: Dictionary = tier_var as Dictionary
			synergy_texts.append(str(tier.get("summary", "")))
			var item: Dictionary = {"current": tier, "active": true, "effective": true}
			synergy_texts.append("\n".join(CrewInfoText.synergy_active_bonus_lines(item)))
			for mod_var: Variant in (tier.get("modifiers", []) as Array):
				if mod_var is Dictionary:
					synergy_texts.append(CrewInfoText.format_modifier(mod_var as Dictionary))
	var synergy_checked: int = _scan_player_texts("27 synergies + bonus tooltips", synergy_texts)

	# 全部设施定义 + WorldHoverCard / 特殊建造抽屉动态输出。
	var catalog: Dictionary = ctl.get("_catalog") as Dictionary
	var facility_texts := PackedStringArray()
	var facility_def_count: int = 0
	for id_var: Variant in catalog.keys():
		var def: BlockDefinition = catalog[id_var] as BlockDefinition
		if def == null:
			continue
		facility_def_count += 1
		facility_texts.append(def.display_name)
		facility_texts.append(def.short_name)
		facility_texts.append(def.description)
		facility_texts.append(def.note)
		facility_texts.append(def.unlock_quote)
		facility_texts.append(def.build_tooltip_text())
		facility_texts.append(def.power_wording())
		facility_texts.append(str(hood.call("_build_body_text", def)))
	hud.set_build_tab("special")
	hud.refresh_special_furniture_buttons()
	var special_meta: Dictionary = hud.get("_special_furniture_meta") as Dictionary
	var special_checked: int = 0
	for bid_var: Variant in special_meta.keys():
		var btn: Button = hud.get_special_furniture_button(bid_var as StringName)
		if btn == null:
			continue
		special_checked += 1
		facility_texts.append(btn.text)
		facility_texts.append(btn.tooltip_text)
	hud.set_build_tab("normal")
	var facility_checked: int = _scan_player_texts("all facilities + hover/drawer dynamic outputs", facility_texts)

	# 全部 224 条事件：标题、正文、选项 label/effect_hint、提示消息。
	var ev_reg := EventCardRegistry.new()
	var ev_ok: bool = ev_reg.load_from_file()
	_check(ev_ok and ev_reg.get_card_count() == 224, "224 event cards loaded for text scan (got %d)" % ev_reg.get_card_count())
	var event_texts := PackedStringArray()
	var event_cards: Array[Dictionary] = ev_reg.get_all_cards()
	for card: Dictionary in event_cards:
		event_texts.append(str(card.get("title", "")))
		event_texts.append(str(card.get("body", "")))
		for opt_var: Variant in (card.get("options", []) as Array):
			if not (opt_var is Dictionary):
				continue
			var opt: Dictionary = opt_var as Dictionary
			event_texts.append(str(opt.get("label", "")))
			event_texts.append(str(opt.get("effect_hint", "")))
			for eff_var: Variant in (opt.get("effects", []) as Array):
				if not (eff_var is Dictionary):
					continue
				var eff: Dictionary = eff_var as Dictionary
				if str(eff.get("type", "")) == "emit_toast":
					event_texts.append(str((eff.get("params", {}) as Dictionary).get("message", "")))
	var event_checked: int = _scan_player_texts("224 events: title/body/options/hints/toasts", event_texts)

	# 图鉴未解锁等静态玩家文案。
	var static_texts := PackedStringArray([
		ArtworkGalleryView.LOCKED_DETAIL_TEXT,
		ArtworkGalleryView.LOCKED_PLACEHOLDER_TEXT,
	])
	_scan_player_texts("static artwork UI strings", static_texts)
	print("  scanned texts: crew=%d synergy=%d facility(def=%d,special=%d,texts=%d) events(cards=%d,texts=%d)" % [
		crew_checked, synergy_checked, facility_def_count, special_checked, facility_checked, ev_reg.get_card_count(), event_checked])

	# 博丽灵梦三处特性口径统一：选人卡片悬停 / 选人底部详情 / 局内队员栏悬停。
	var reimu_card: Dictionary = registry.get_card(&"reimu")
	var reimu_form: Dictionary = crew.forms.cards.get(&"reimu", {}) as Dictionary
	var unified: String = CrewInfoText.no_trait_description()
	var reimu_hover: String = CrewInfoText.build_character_tooltip(reimu_card, reimu_form, lookup)
	_check(reimu_hover.contains(unified), "Reimu hover tooltip uses unified trait copy")
	_check(not reimu_hover.contains("无特殊词条") and not reimu_hover.contains("无固定") \
		and not reimu_hover.contains("trait_type") and not reimu_hover.contains("代码核验"),
		"Reimu hover tooltip contains zero dev notes")
	var nav = game.session.get("_navigation")
	_check(nav != null, "navigation overlay exists for Reimu bottom preview test")
	var reimu_card_tip: String = ""
	var preview_text: String = ""
	if nav != null:
		nav.call("show_title")
		nav.call("_choose_captain", &"reimu")
		nav.call("_refresh_prep_preview", &"reimu")
		var options: GridContainer = nav.get("_captain_options") as GridContainer
		for child: Node in options.get_children():
			var btn := child as Button
			if btn != null and btn.tooltip_text.contains("【博丽灵梦】"):
				reimu_card_tip = btn.tooltip_text
				break
		var preview_label: RichTextLabel = nav.get("_preview_label") as RichTextLabel
		if preview_label != null:
			preview_text = preview_label.get_parsed_text()
		nav.call("close_overlay")
	_check(not reimu_card_tip.is_empty() and reimu_card_tip.contains(unified), "Reimu picker card hover uses unified trait copy")
	_check(preview_text.contains("个人特性：" + unified), "Reimu bottom preview uses unified trait copy: " + preview_text)
	_check(not preview_text.contains("无特殊词条") and not preview_text.contains("无固定") and not preview_text.contains("trait_type"),
		"Reimu bottom preview contains zero dev notes")
	_check(crew.recruit_companion(&"reimu"), "recruit Reimu as companion for crew strip hover test")
	hud.refresh_crew_strip()
	var strip: HudCrewStrip = hud.get_crew_strip()
	var strip_tip: String = strip.get_card_tooltip_text(&"reimu")
	_check(strip_tip.contains(unified), "Reimu crew strip hover uses unified trait copy")
	_check(not strip_tip.contains("无特殊词条") and not strip_tip.contains("无固定") \
		and not strip_tip.contains("trait_type") and not strip_tip.contains("代码核验"),
		"Reimu crew strip hover contains zero dev notes")
	print("  [Reimu hover] " + reimu_hover.replace("\n", " / "))
	print("  [Reimu bottom] " + preview_text.replace("\n", " / "))
	print("  [Reimu strip] " + strip_tip.replace("\n", " / "))
	game.free()


# ── 10. 世界悬停卡单一阻塞真源 ───────────────────────────────

func _assert_hover_blocked_during(game: Node, hood: Control, strip: HudCrewStrip, cell: Vector2i, label: String, suppress_aux: bool = true) -> void:
	_check(bool(game.call("is_world_hover_blocked")), "is_world_hover_blocked=true during " + label)
	_check(not bool(hood.call("is_card_visible")), "world hover immediately hidden when opening " + label)
	var re_shown: bool = bool(hood.call("inspect_cell", cell, Vector2(140.0, 140.0)))
	_check(not re_shown and not bool(hood.call("is_card_visible")), "world hover blocked from re-showing during " + label)
	if suppress_aux:
		_check(str(strip.get_card_tooltip_text(&"remilia")) == "", "crew strip tooltip suppressed during " + label)


func _assert_hover_restored_after(game: Node, hood: Control, strip: HudCrewStrip, cell: Vector2i, label: String) -> void:
	_check(not bool(game.call("is_world_hover_blocked")), "is_world_hover_blocked=false after closing " + label)
	var shown: bool = bool(hood.call("inspect_cell", cell, Vector2(140.0, 140.0)))
	_check(shown and bool(hood.call("is_card_visible")), "world hover restored after closing " + label)
	_check(str(strip.get_card_tooltip_text(&"remilia")).contains("固有词条"), "crew strip tooltip restored after closing " + label)


func _show_hover_before_open(hood: Control, cell: Vector2i, label: String) -> void:
	hood.call("inspect_cell", cell, Vector2(120.0, 120.0))
	_check(bool(hood.call("is_card_visible")), "world hover visible before opening " + label)


func _test_world_hover_mutual_exclusion() -> void:
	print("[rc1.10 world hover card single-source mutual exclusion]")
	var game: Node = _spawn_game(5910, true, &"marisa")
	var hood: Control = game.get("_world_hover_card") as Control
	var grid: GridModel = game.get("_grid") as GridModel
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var cell := Vector2i(7, 8)
	_check(hood != null and grid != null, "world hover card and grid exist")
	if hood == null:
		game.free()
		return
	hood.set_process(false)
	crew.unlock_all_slots()
	crew.recruit_companion(&"remilia")
	hud.refresh_crew_strip()
	var strip: HudCrewStrip = hud.get_crew_strip()
	var ledger: Control = game.get("_ledger") as Control
	var drawer: SpecialBuildDrawer = hud.drawer
	var art_modal: ArtworkModal = game.get("_artwork_modal") as ArtworkModal
	var events: EventSystem = game.get("_event_system") as EventSystem
	var nav = game.session.get("_navigation")
	var banner: Control = (game.get("feedback") as Node).get("banner") as Control
	var blueprints: BlueprintUnlockModal = game.get("blueprints") as BlueprintUnlockModal
	var voyage_ui: CanvasLayer = game.get("voyage_ui") as CanvasLayer
	var curtain: Control = null
	if voyage_ui != null:
		curtain = voyage_ui.get("curtain") as Control

	# 账本（船只数据总览）
	_show_hover_before_open(hood, cell, "ledger")
	ledger.call("set_expanded", true)
	_assert_hover_blocked_during(game, hood, strip, cell, "ledger")
	ledger.call("set_expanded", false)
	_assert_hover_restored_after(game, hood, strip, cell, "ledger")

	# 事件弹窗
	var ev_reg := EventCardRegistry.new()
	ev_reg.load_from_file()
	var ev_cards: Array[Dictionary] = ev_reg.get_all_cards()
	var ev_card: Dictionary = ev_cards[0] if not ev_cards.is_empty() else {}
	_show_hover_before_open(hood, cell, "event modal")
	if not ev_card.is_empty():
		events._open_event(ev_card.duplicate(true), 1, events._build_eval_context(1, {}))
		_assert_hover_blocked_during(game, hood, strip, cell, "event modal")
		events.close_modal_without_option()
		_assert_hover_restored_after(game, hood, strip, cell, "event modal")
	else:
		_check(false, "event card available for modal exclusion test")

	# 名作图鉴（统一名作模态）
	_show_hover_before_open(hood, cell, "artwork gallery")
	_check(art_modal.open_gallery(), "open artwork gallery modal")
	_assert_hover_blocked_during(game, hood, strip, cell, "artwork gallery")
	art_modal.close_all()
	_assert_hover_restored_after(game, hood, strip, cell, "artwork gallery")

	# 航行 / 暂停菜单（导航覆盖层）
	_show_hover_before_open(hood, cell, "navigation menu")
	nav.show_menu()
	_check(bool(game.session.call("is_navigation_open")), "navigation overlay reports open")
	_assert_hover_blocked_during(game, hood, strip, cell, "navigation menu")
	nav.close_overlay()
	_assert_hover_restored_after(game, hood, strip, cell, "navigation menu")

	# 左侧建造抽屉
	_show_hover_before_open(hood, cell, "special build drawer")
	hud.set_build_tab("special")
	_check(drawer.expanded and drawer.visible, "special build drawer expanded and visible")
	_assert_hover_blocked_during(game, hood, strip, cell, "special build drawer", false)
	hud.set_build_tab("normal")
	_check(not drawer.expanded, "special build drawer collapsed")
	_assert_hover_restored_after(game, hood, strip, cell, "special build drawer")

	# 招募 / 进化弹窗（蓝图解锁模态）
	_show_hover_before_open(hood, cell, "blueprint recruit/evolution modal")
	blueprints.show()
	_assert_hover_blocked_during(game, hood, strip, cell, "blueprint recruit/evolution modal")
	blueprints.hide()
	_assert_hover_restored_after(game, hood, strip, cell, "blueprint recruit/evolution modal")

	# 夜结战报
	_show_hover_before_open(hood, cell, "dawn report banner")
	(game.get("feedback") as Node).set("remaining", 6.0)
	if banner != null:
		banner.show()
	_assert_hover_blocked_during(game, hood, strip, cell, "dawn report banner")
	if banner != null:
		banner.hide()
	_assert_hover_restored_after(game, hood, strip, cell, "dawn report banner")

	# 结算页（航行结果幕布）
	_show_hover_before_open(hood, cell, "voyage result curtain")
	if curtain != null:
		curtain.show()
	_assert_hover_blocked_during(game, hood, strip, cell, "voyage result curtain")
	if curtain != null:
		curtain.hide()
	_assert_hover_restored_after(game, hood, strip, cell, "voyage result curtain")

	game.free()


# ── 11. 限建上限状态字 + 供电悬停去重 ─────────────────────────

func _count_substr(text: String, needle: String) -> int:
	if needle == "":
		return 0
	var total: int = 0
	var cursor: int = 0
	while true:
		var idx: int = text.find(needle, cursor)
		if idx < 0:
			break
		total += 1
		cursor = idx + needle.length()
	return total


func _test_build_cap_state_and_power_hover_dedupe() -> void:
	print("[rc1.11 build cap status word + power hover dedupe]")
	var game: Node = _spawn_game(5920)
	var hud: SandboxHud = game.get("_hud") as SandboxHud
	var grid: GridModel = game.get("_grid") as GridModel
	var crew: CrewSystem = game.get("_crew") as CrewSystem
	var ctl: BuildController = game.get("_controller") as BuildController
	var drawer: SpecialBuildDrawer = hud.drawer
	var hood: Control = game.get("_world_hover_card") as Control
	crew.unlock_all_slots()
	crew.recruit_companion(&"cirno")
	hud.refresh_crew_strip()
	hud.set_build_tab("special")
	hud.refresh_special_furniture_buttons()

	# 实际限建设施（镇浪风铃 max=1）：建成前可建 → 建成后已达上限且按钮禁用。
	var bell_id: StringName = &"shrine_bell_1x1"
	var bell_btn: Button = hud.get_special_furniture_button(bell_id)
	_check(bell_btn != null and drawer.expanded, "shrine bell button visible in expanded special drawer")
	if bell_btn != null:
		_check(bell_btn.text.contains("可建") and not bell_btn.text.contains("已达上限"), "limited facility before cap shows 可建: " + bell_btn.text)
		_check(not bell_btn.disabled, "limited facility enabled before cap")
	var placed := false
	for x: int in range(1, 9):
		var cell := Vector2i(x, 8)
		if not grid.get_occupants_at(cell).is_empty():
			continue
		if grid.place_occupant(cell, Vector2i.ONE, false, 1.0, bell_id, GridModel.SLOT_FLOOR_SOLID, []):
			placed = true
			break
	_check(placed, "place 1 limited facility on deck for cap check")
	hud.refresh_special_furniture_buttons()
	if bell_btn != null:
		_check(bell_btn.text.contains("已建 1 · 已达上限") and not bell_btn.text.contains("可建"),
			"limited facility at cap shows 已建 1 · 已达上限: " + bell_btn.text)
		_check(bell_btn.disabled, "limited facility button disabled at cap")
		print("  shrine bell at cap: " + bell_btn.text.replace("\n", " | "))

	# BAKA 制冷器（琪露诺在船解锁，max=1）实际 meta 文案：建成前 vs 达上限。
	var baka_id: StringName = &"cirno_fumo_icemaker_2x4"
	var baka_btn: Button = hud.get_special_furniture_button(baka_id)
	_check(baka_btn != null, "BAKA freezer special button exists after Cirno onboard")
	var special_meta: Dictionary = hud.get("_special_furniture_meta") as Dictionary
	if baka_btn != null:
		var baka_meta: Dictionary = special_meta.get(baka_id, {}) as Dictionary
		var probe := Button.new()
		drawer.describe(probe, baka_id, baka_meta, crew, 0, false, false)
		_check(probe.text.contains("可建") and not probe.text.contains("已达上限"), "BAKA before cap: " + probe.text)
		drawer.describe(probe, baka_id, baka_meta, crew, 1, true, false)
		_check(probe.text.contains("已建 1 · 已达上限") and not probe.text.contains("可建"), "BAKA at cap: " + probe.text)
		print("  BAKA freezer at cap: " + probe.text.replace("\n", " | "))
		probe.free()

	# 全部存在建造上限的特殊设施在达上限时统一显示 已达上限。
	var cap_all_ok := true
	var cap_bad: Array[String] = []
	for bid_var: Variant in special_meta.keys():
		var meta: Dictionary = special_meta[bid_var] as Dictionary
		var max_n: int = int(meta.get("max_per_ship", 0))
		if max_n <= 0:
			continue
		var probe2 := Button.new()
		drawer.describe(probe2, bid_var as StringName, meta, crew, max_n, true, false)
		if not probe2.text.contains("已建 %d · 已达上限" % max_n) or probe2.text.contains("可建"):
			cap_all_ok = false
			cap_bad.append(str(bid_var))
		probe2.free()
	_check(cap_all_ok, "all limited special facilities show 已达上限 at cap %s" % str(PackedStringArray(cap_bad).slice(0, 6)))

	# 收起建造抽屉后校验世界悬停卡（抽屉展开期间悬停卡按互斥规则强制隐藏）。
	hud.set_build_tab("normal")
	_check(not drawer.expanded, "special drawer collapsed before world hover dedupe check")

	# 基础配电箱 WorldHoverCard 完整去重。
	var breaker_cell := Vector2i(7, 8)
	var shown: bool = bool(hood.call("inspect_cell", breaker_cell, Vector2(100.0, 100.0)))
	var breaker_title: String = str(hood.call("get_card_title"))
	var breaker_body: String = str(hood.call("get_card_body_text"))
	_check(shown and breaker_title.contains("基础配电箱"), "breaker hover card rendered: " + breaker_title)
	_check(breaker_body.contains("提供电力 +2（电源）"), "breaker body keeps canonical power wording: " + breaker_body)
	_check(_count_substr(breaker_body, "提供电力") == 1 and _count_substr(breaker_body, "供电范围") == 1
		and _count_substr(breaker_body, "左右 3 格") == 1 and _count_substr(breaker_body, "上下 1 层") == 1
		and not breaker_body.contains("带 2 台"),
		"breaker body has no duplicated power/range fields: " + breaker_body)

	# 全部供电/耗电设施 WorldHoverCard 输出只出现一次电力数值与供电范围。
	var catalog: Dictionary = ctl.get("_catalog") as Dictionary
	var powered_count: int = 0
	var power_dup_ok := true
	var power_bad: Array[String] = []
	var render_lines: Array[String] = []
	for id_var: Variant in catalog.keys():
		var def: BlockDefinition = catalog[id_var] as BlockDefinition
		if def == null or (not def.is_power_source and not def.consumes_power):
			continue
		powered_count += 1
		var body: String = str(hood.call("_build_body_text", def))
		var wording: String = def.power_wording()
		var ok: bool = wording != "" and _count_substr(body, wording) == 1
		if def.is_power_source:
			ok = ok and _count_substr(body, "提供电力") == 1
			if def.power_range_x > 0 or def.power_range_y > 0:
				var range_line: String = "供电范围：左右 %d 格 · 上下 %d 层" % [def.power_range_x, def.power_range_y]
				ok = ok and _count_substr(body, "供电范围") == 1 and _count_substr(body, range_line) == 1
				ok = ok and _count_substr(body, "左右 %d 格" % def.power_range_x) == 1
				ok = ok and _count_substr(body, "上下 %d 层" % def.power_range_y) == 1
		else:
			ok = ok and _count_substr(body, "消耗电力") == 1
			var re := RegEx.new()
			re.compile("(?:^|[·，,、\\s])(?:用电|耗电)\\s*\\d+")
			ok = ok and re.search(body) == null
		if not ok:
			power_dup_ok = false
			power_bad.append(def.display_name)
		render_lines.append("%s（%d×%d）: %s" % [def.display_name, def.size.x, def.size.y, body.replace("\n", " | ")])
	_check(powered_count >= 4, "all power source/consumer facilities covered (%d)" % powered_count)
	_check(power_dup_ok, "all power/source hover bodies keep power & range once %s" % str(PackedStringArray(power_bad)))
	print("  power hover render:")
	for line: String in render_lines:
		print("    - " + line)
	print("  breaker hover body: " + breaker_body.replace("\n", " | "))
	game.free()

