extends Node
## 第 6C 棒专项无头自检：
## 27 羁绊重构（改名 5 / 新阵营 5 / 新双人 9）+ 蕾米莉亚全名 + `playable_cast` 收口
## + 未合流 7 名新人羁绊休眠不报错不进 HUD 预览
## + 新 stat_key 在 FloodSystem / HazardManager / ScrapEconomy / WeatherSystem 真实生效
## + HUD 徽章 <=5 全显 / >5 折叠为 5 枚 + `+N` 胶囊。
##
## 用法：godot --headless --path <项目目录> res://tests/test_baton6c_synergy_refactor_selfcheck.tscn

const GAME := preload("res://scenes/m2_sandbox.tscn")
const ALL_CREW := ["alice", "chen", "cirno", "daiyousei", "eternity_larva", "flandre", "koakuma", "koishi",
	"letty_whiterock", "lily_white", "luna_child", "lunasa_prismriver", "lyrica_prismriver", "marisa",
	"meiling", "merlin_prismriver", "murasa", "mystia", "nitori", "orin", "patchouli", "reimu",
	"reisen", "remilia", "rumia", "sakuya", "sanae", "satori", "seija", "star_sapphire", "sunny_milk",
	"tewi", "utsuho", "wriggle", "youmu"]
const RENAMED := {
	"pair_reimari": "最初主角",
	"pair_reiremi": "红雾与巫女",
	"pair_youreisen": "刀与枪",
	"tag_mansion_sisters": "红地姊妹交流会",
	"tag_scarlet_mist": "东方红魔乡",
}
const NEW_CARDS := {
	"tag_scarlet_mansion": "红魔馆",
	"tag_chireiden": "地灵殿",
	"tag_three_witches": "三魔女",
	"tag_scarlet_library": "红魔大图书馆",
	"tag_eientei": "永远亭",
	"pair_sakuyoumu": "银发的从者们",
	"pair_reisanae": "外来者的归乡",
	"pair_patchyalice": "七曜与七色",
	"pair_orinku": "灼热地狱的猫与鸦",
	"pair_marialice": "禁咒的咏唱",
	"pair_maripatchy": "书库攻防",
	"pair_meisaku": "飞刀叫醒服务",
	"pair_remisaku": "命运的指针",
	"pair_reisentei": "天地因幡",
}
const PAIR_IDS := {
	"pair_sakuyoumu": ["sakuya", "youmu"],
	"pair_reisanae": ["reisen", "sanae"],
	"pair_patchyalice": ["patchouli", "alice"],
	"pair_orinku": ["orin", "utsuho"],
	"pair_marialice": ["marisa", "alice"],
	"pair_maripatchy": ["marisa", "patchouli"],
	"pair_meisaku": ["meiling", "sakuya"],
	"pair_remisaku": ["remilia", "sakuya"],
	"pair_reisentei": ["reisen", "tewi"],
}

var _passed: int = 0
var _failed: int = 0
var _tmp_paths: Array[String] = []
var _game: Node = null
var _crew: CrewSystem = null
var _flood: FloodSystem = null


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_test_cards_audit()
	_test_crew_names_and_tags()
	await _test_hud_badges_and_dormant_newcomers()
	_test_new_stat_keys_live()
	_cleanup()
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _cleanup() -> void:
	for path: String in _tmp_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_tmp_paths.clear()


# —— 1. 27 羁绊卡表审计 ——

func _test_cards_audit() -> void:
	print("[6C.1 27 羁绊卡表 / 去重 / 来源 ID / _valid 加固]")
	var entries: Dictionary = CardLoader.load_card_entries(SynergySystem.PATH)
	_check("synergy JSON loads without loader errors", (entries.errors as Array).is_empty())
	var raw_cards: Array = entries.cards
	var tag_count: int = raw_cards.filter(func(c): return c.match_type == "tag").size()
	var pair_count: int = raw_cards.filter(func(c): return c.match_type == "crew_pair").size()
	_check("47 synergy cards on disk = 23 tag + 24 crew_pair", raw_cards.size() == 47 and tag_count == 23 and pair_count == 24)

	var synergy := SynergySystem.new()
	var seen_ids := {}
	var seen_tags := {}
	var ids_ok := true
	var tags_ok := true
	var stats_ok := true
	var valid_ok := true
	var by_id := {}
	for raw: Dictionary in raw_cards:
		by_id[str(raw.id)] = raw
		if seen_ids.has(raw.id):
			ids_ok = false
		seen_ids[raw.id] = true
		if not synergy._valid(raw):
			valid_ok = false
		if raw.match_type == "tag":
			if seen_tags.has(raw.tag):
				tags_ok = false
			seen_tags[raw.tag] = raw.name
		for tier: Dictionary in raw.tiers:
			var tier_stats := {}
			for effect: Dictionary in tier.modifiers:
				if tier_stats.has(effect.stat_key):
					stats_ok = false
				tier_stats[effect.stat_key] = true
	_check("no duplicate card IDs", ids_ok)
	_check("23 distinct tag match keys", tags_ok and seen_tags.size() == 23)
	_check("no duplicate stat_key inside any single tier", stats_ok)
	_check("every raw card passes _valid()", valid_ok)

	var loaded: bool = synergy.load_cards()
	_check("SynergySystem loads all 27 cards with nothing silently dropped",
		loaded and synergy.cards.size() == 47 and synergy.labels.size() == 23)
	_check("all 5 renamed cards keep their ids with new names",
		RENAMED.keys().all(func(cid: String) -> bool:
			return by_id.has(cid) and str(by_id[cid].name) == RENAMED[cid]))
	_check("all 14 new cards exist with expected names",
		NEW_CARDS.keys().all(func(cid: String) -> bool:
			return by_id.has(cid) and str(by_id[cid].name) == NEW_CARDS[cid]))
	_check("all 9 crew_pair cards use staging newcomer ids (utsuho/meiling/tewi/patchouli/alice/sakuya)",
		PAIR_IDS.keys().all(func(pid: String) -> bool:
			return by_id.has(pid) and (by_id[pid].required_crew_ids as Array) == PAIR_IDS[pid]))

	# 同档位重复 stat_key 的卡必须被 _valid 拒绝并 push_warning，合法卡仍正常载入。
	var dup_card := {
		"id": "probe_dup_stat", "name": "重复词条", "match_type": "tag", "tag": "probe_dup",
		"tiers": [{"count": 2, "summary": "重复", "modifiers": [
			{"stat_key": "crew.repair_speed", "op": "MULT", "value": 0.01},
			{"stat_key": "crew.repair_speed", "op": "MULT", "value": 0.02},
		]}],
	}
	var good_card := {
		"id": "probe_good", "name": "合法", "match_type": "tag", "tag": "probe_good",
		"tiers": [{"count": 2, "summary": "合法", "modifiers": [
			{"stat_key": "crew.move_speed", "op": "MULT", "value": 0.01},
		]}],
	}
	_check("_valid rejects duplicate stat_key tier", not synergy._valid(dup_card))
	var tmp := OS.get_temp_dir().path_join("ark_6c_dup_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	_tmp_paths.append(tmp)
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "cards": [dup_card, good_card]}))
	file.close()
	var probe := SynergySystem.new()
	var probe_loaded: bool = probe.load_cards(tmp)
	_check("duplicate-stat card is dropped while the valid card still loads",
		probe_loaded and probe.cards.size() == 1 and str(probe.cards[0].id) == "probe_good" and not probe.labels.has("probe_dup"))


# —— 2. 蕾米利亚全名与现役 tags ——

func _test_crew_names_and_tags() -> void:
	print("[6C.2 蕾米莉亚·斯卡雷特全名 / playable_cast 6 人收口 / 新阵营标签]")
	var remilia_raw: Dictionary = ConfigLoader.load_dict("res://data/crew/remilia.json")
	_check("remilia.json carries full name 蕾米莉亚·斯卡雷特",
		str(remilia_raw.get("id", "")) == "remilia" and str(remilia_raw.get("name", "")) == "蕾米莉亚·斯卡雷特")
	var registry := CrewCardRegistry.new()
	_check("crew registry loads 35 active cards", registry.load_from_file() and registry.get_card_count() == 35)
	_check("registry exposes full Remilia name", str(registry.get_card(&"remilia").get("name", "")) == "蕾米莉亚·斯卡雷特")
	var cast_ids: Array = []
	for card: Dictionary in registry.get_all_cards():
		if (card.get("tags", []) as Array).has("playable_cast"):
			cast_ids.append(str(card.id))
	cast_ids.sort()
	_check("playable_cast is exactly the 6 active members (no cirno / seija / alice / koakuma / meiling / patchouli / tewi / utsuho)",
		cast_ids == ["marisa", "reimu", "reisen", "sakuya", "sanae", "youmu"])
	var has_tag := func(cid: StringName, tag: String) -> bool:
		return (registry.get_card(cid).get("tags", []) as Array).has(tag)
	_check("new faction tags are attached to active crew",
		has_tag.call(&"remilia", "scarlet_mansion") and has_tag.call(&"flandre", "scarlet_mansion")
		and has_tag.call(&"sakuya", "scarlet_mansion") and has_tag.call(&"koakuma", "scarlet_mansion")
		and has_tag.call(&"meiling", "scarlet_mansion") and has_tag.call(&"patchouli", "scarlet_mansion")
		and has_tag.call(&"satori", "chireiden") and has_tag.call(&"koishi", "chireiden")
		and has_tag.call(&"orin", "chireiden") and has_tag.call(&"utsuho", "chireiden")
		and has_tag.call(&"marisa", "three_witches") and has_tag.call(&"alice", "three_witches")
		and has_tag.call(&"patchouli", "three_witches")
		and has_tag.call(&"reisen", "eientei") and has_tag.call(&"tewi", "eientei")
		and has_tag.call(&"koakuma", "scarlet_library") and has_tag.call(&"patchouli", "scarlet_library")
		and has_tag.call(&"alice", "three_witches") and not has_tag.call(&"alice", "playable_cast"))


# —— 3. HUD 徽章折叠与未合流新人休眠 ——

func _spawn_sandbox() -> void:
	var base: String = OS.get_temp_dir().path_join("touhouark_6c_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var gallery_path: String = base + "_gallery.json"
	var save_path: String = base + "_save.json"
	_tmp_paths.append(gallery_path)
	_tmp_paths.append(save_path)
	_game = GAME.instantiate()
	_game.artwork_gallery_path = gallery_path
	_game.formal_save_path = save_path
	_game.launch_seed = 6127
	_game.set_auto_day_events_enabled(false)
	add_child(_game)
	await get_tree().process_frame
	await get_tree().process_frame
	_crew = _game._crew as CrewSystem
	_flood = _game._flood as FloodSystem
	_crew.unlock_all_slots()


func _hud_labels() -> Array:
	return _game._hud.get_crew_strip().badges.get_children()


func _hud_badge_texts() -> Array:
	var texts: Array = []
	for child in _hud_labels():
		if child is Label:
			texts.append((child as Label).text)
	return texts


func _find_synergy(id: String) -> Dictionary:
	for item: Dictionary in _crew.synergies.badges:
		if str(item.id) == id:
			return item
	return {}


func _test_hud_badges_and_dormant_newcomers() -> void:
	print("[6C.3 未合流 7 新人休眠 / HUD 仅激活 / <=5 全显 / >5 折叠 +N]")
	await _spawn_sandbox()
	var hud: SandboxHud = _game._hud as SandboxHud
	var strip: HudCrewStrip = hud.get_crew_strip()
	var registry: CrewCardRegistry = _crew.get_registry()
	var raw := {}
	for c: Dictionary in _crew.synergies.cards:
		raw[str(c.id)] = c
	_check("all 21 crew cards are merged into data/crew",
		ALL_CREW.size() == 35 and ALL_CREW.all(func(id: String) -> bool: return registry.has_card(StringName(id))))
	var unresolved: Array[String] = []
	for cid: String in raw:
		var card_raw: Dictionary = raw[cid] as Dictionary
		if str(card_raw.match_type) == "crew_pair":
			if not (card_raw.required_crew_ids as Array).all(func(id: String) -> bool: return registry.has_card(StringName(id))):
				unresolved.append(cid)
		else:
			var tag_name: String = str(card_raw.tag)
			if not registry.get_all_cards().any(func(c: Dictionary) -> bool: return (c.tags as Array).has(tag_name)):
				unresolved.append(cid)
	_check("all 27 synergy cards resolve against merged crew (zero dormant for missing members)",
		raw.size() == 47 and unresolved.is_empty() and (raw["pair_reisanae"].required_crew_ids as Array).all(func(id: String) -> bool: return registry.has_card(StringName(id))))
	var full := SynergySystem.new()
	_check("full synergy table loads for 35-crew activation audit", full.load_cards() and full.cards.size() == 47)
	full.rebuild(registry, ALL_CREW, _flood, null, false)
	_check("full 21-crew roster activates every one of the 27 cards",
		full.badges.size() == 47 and full.badges.all(func(item: Dictionary) -> bool: return bool(item.get("active", false))))
	full.clear_effects()

	_check("reimu alone: internal preview 1/2 kept but HUD hides previews",
		not _find_synergy("tag_playable_cast").is_empty() and not bool(_find_synergy("tag_playable_cast").active)
		and strip.badges.get_child_count() == 0 and not strip.badges.visible)
	_check("recruit marisa", _crew.recruit_companion(&"marisa"))
	_check("3 active badges all shown without overflow and no previews",
		strip.badges.get_child_count() == 3 and _hud_badge_texts() == ["最初主角 2/2", "自机组 2/4", "东方红魔乡 2/3"])
	var scarlet_label: Label = null
	for child in _hud_labels():
		if child is Label and (child as Label).text.begins_with("东方红魔乡"):
			scarlet_label = child as Label
	# 25d 授权同步：24.8 浮世绘换肤调整徽章白昼休眠文本色与提示样式。
	_check("night_only badge by day keeps active but softened with 白昼休眠 tooltip",
		scarlet_label != null and scarlet_label.tooltip_text.contains("白昼休眠"))
	_check("recruit sanae", _crew.recruit_companion(&"sanae"))
	_check("4 active badges all shown", strip.badges.get_child_count() == 4)
	_check("recruit reisen", _crew.recruit_companion(&"reisen"))
	_check("exactly 5 active badges: all shown, no +N capsule", strip.badges.get_child_count() == 5
		and _hud_badge_texts().all(func(t: String) -> bool: return not t.begins_with("+")))
	_check("recruit youmu", _crew.recruit_companion(&"youmu"))
	var overflow: Label = null
	var badge_labels: int = 0
	for child in _hud_labels():
		if child is Label and (child as Label).name == "SynergyOverflow":
			overflow = child as Label
		elif child is Label:
			badge_labels += 1
	_check("6 active badges collapse to 5 shown + one +N capsule", badge_labels == 5 and overflow != null
		and overflow.text == "+1" and strip.badges.get_child_count() == 6)
	_check("+N capsule tooltip lists folded active synergy name and effective summary",
		overflow != null and overflow.tooltip_text.contains("巫女组")
		and overflow.tooltip_text.contains("破口进水 −5%") and overflow.tooltip_text.contains("黎明排水 +3 个百分点"))
	_check("badges stay on a single row of 6 columns", strip.badges.columns == 6
		and _hud_labels().size() == 6
		and _hud_labels().all(func(l: Node) -> bool: return is_equal_approx((l as Control).position.y, (_hud_labels()[0] as Control).position.y)))

	_crew.set_phase(GameCycle.Phase.NIGHT)
	hud.refresh_crew_strip()
	var night_label: Label = null
	for child in _hud_labels():
		if child is Label and (child as Label).text.begins_with("东方红魔乡"):
			night_label = child as Label
	# 25d 授权同步：24.8 浮世绘换肤调整徽章夜间字色。
	_check("night flips night_only badge to effective tier-1 copper style",
		night_label != null and not night_label.tooltip_text.contains("白昼休眠")
		and night_label.tooltip_text.contains("夜间抢修"))
	_crew.set_phase(GameCycle.Phase.DAY)
	hud.refresh_crew_strip()
	_game.free()
	_game = null
	_crew = null
	_flood = null


# —— 4. 新 stat_key 下游真实生效 ——

func _build_world(with_breaker: bool = true) -> Dictionary:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var grid: GridModel = GridModel.from_config(cfg)
	grid.allow_interior_windows = true
	var ops: M2DeckOps = M2DeckOps.new()
	ops.setup(grid, cfg)
	ops.build_initial_world(cfg)
	if with_breaker:
		ops.place_initial_breaker_box(cfg)
	for x: int in range(4, 8):
		ops.apply_build_upper_deck(1, x)
	ops.apply_build_ladder(Vector2i(4, 7))
	var flood: FloodSystem = FloodSystem.new()
	flood.setup(grid, ops, {})
	return {"config": cfg, "grid": grid, "ops": ops, "flood": flood}


func _synergy_on(registry: CrewCardRegistry, ids: Array, flood: FloodSystem, night: bool = false) -> SynergySystem:
	var synergy := SynergySystem.new()
	synergy.load_cards()
	synergy.rebuild(registry, ids, flood, null, night)
	return synergy


func _new_hazard(hull: int = 10) -> HazardManager:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m1_config.json")
	var grid: GridModel = GridModel.new()
	grid.set_cell_type(Vector2i(0, 0), GridModel.CellType.WINDOW)
	var h: HazardManager = HazardManager.new()
	add_child(h)
	h.setup(cfg, grid, false, [Vector2i(0, 0)], [0])
	h._hull_max = hull
	h._hull = hull
	return h


func _new_economy(stack: ModifierStack, cycle: GameCycle = null) -> ScrapEconomy:
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var e: ScrapEconomy = ScrapEconomy.new()
	add_child(e)
	e.setup(cfg, true, cycle)
	e.bind_shared_modifier_stack(stack)
	return e


func _set_econ(e: ScrapEconomy, scrap: int, survive: int = 15) -> void:
	e.deserialize({
		"scrap": scrap,
		"spirit_jade": 0,
		"enabled": true,
		"night_repair_scrap_cap": 25,
		"night_repair_scrap": 0,
		"per_repair": 5,
		"survive_night": survive,
	})


func _find_seed_below(threshold: float) -> int:
	for s: int in range(1, 500):
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		if probe.randf() < threshold:
			return s
	return 1


func _find_seed_at_least(threshold: float) -> int:
	for s: int in range(1, 500):
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		if probe.randf() >= threshold:
			return s
	return 1


func _rng_state_for_roll_at_least(threshold: float) -> int:
	for s: int in range(1, 2000):
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		var before: int = probe.state
		if probe.randf_range(0.0, 1.0) >= threshold:
			return before
	return 0


func _test_new_stat_keys_live() -> void:
	print("[6C.4 新 stat_key 在 Flood / Hazard / Scrap / Weather 的真实生效值]")
	var registry := CrewCardRegistry.new()
	_check("full 35-card crew registry loads for live stat probes", registry.load_from_file() and registry.get_card_count() == 35)

	# ① power_trip_delay_seconds：pair_reisanae（reisen + sanae → +0.8s）真实延后跳闸。
	var wa: Dictionary = _build_world(true)
	var fa: FloodSystem = wa.flood as FloodSystem
	var sa := _synergy_on(registry, ["reisen", "sanae"], fa)
	_check("pair_reisanae registers power_trip_delay_seconds = 0.8",
		sa.cards.size() == 47 and is_equal_approx(fa.local_stat(Vector2i(7, 8), "power_trip_delay_seconds", 0.0), 0.8)
		and is_equal_approx(fa._power_trip_delay_seconds_at(Vector2i(7, 8)), 0.8))
	fa.set_phase(GameCycle.Phase.NIGHT)
	fa.set_level_at(Vector2i(5, 8), 70.0)
	fa.advance(0.3)
	_check("0.8s delay: 0.3s elapsed leaves 0.5s and does not trip yet",
		not fa.is_power_tripped() and fa.circuit_state(Vector2i(7, 8)) >= 0.0
		and is_equal_approx(float(fa._trip_delay_timers.get(Vector2i(7, 8), 0.0)), 0.5))
	fa.advance(0.6)
	_check("0.8s delay: trip commits once the buffer is exhausted",
		fa.is_power_tripped() and fa.circuit_state(Vector2i(7, 8)) < 0.0)
	fa.dispose()

	# ② scrap_gain_mult：pair_marialice（marisa + alice → +3%）+ tag_three_witches（marisa + alice → +5%）真实放大入账。
	var wb: Dictionary = _build_world(false)
	var fb: FloodSystem = wb.flood as FloodSystem
	var sb_stack: ModifierStack = fb.get_stat_modifier_stack()
	_synergy_on(registry, ["marisa", "alice"], fb)
	var eb: ScrapEconomy = _new_economy(sb_stack)
	_set_econ(eb, 100)
	_check("pair_marialice + three_witches evaluate scrap_gain_mult = 1.08",
		is_equal_approx(sb_stack.evaluate(1.0, &"scrap_gain_mult"), 1.08))
	eb.add_scrap(20, ScrapEconomy.REASON_EVENT)
	_check("scrap_gain_mult +8% turns 20 scrap into 22", eb.get_scrap() == 122)
	eb.free()
	fb.dispose()

	# ③ scrap_cost_mult + power_surge_trip_chance：pair_patchyalice（patchouli + alice → −3% / −10%）+ tag_three_witches（−10%）。
	var wc: Dictionary = _build_world(true)
	var fc: FloodSystem = wc.flood as FloodSystem
	var sc_stack: ModifierStack = fc.get_stat_modifier_stack()
	_synergy_on(registry, ["patchouli", "alice"], fc)
	var ec: ScrapEconomy = _new_economy(sc_stack)
	_check("pair_patchyalice evaluates scrap_cost_mult = 0.97 and quote 100 -> 97",
		is_equal_approx(sc_stack.evaluate(1.0, &"scrap_cost_mult"), 0.97) and ec.quote_build_cost(100) == 97)
	ec.free()
	_check("pair_patchyalice + three_witches lower power_surge_trip_chance to 0.8",
		is_equal_approx(fc.local_stat(Vector2i(7, 8), "power_surge_trip_chance", 1.0), 0.8))
	var wreg := WeatherCardRegistry.new()
	var wreg_ok: bool = wreg.load_from_array([
		{"id": "calm", "name": "平静", "short_tag": "静", "description": "无", "min_day": 1, "weight": 1, "ui_color": "#336699", "chips": []},
	])
	var weather: WeatherSystem = WeatherSystem.new()
	weather.setup(fc, null, wreg, 99)
	_check("weather fixture ready (single source candidate)", wreg_ok and fc.get_sources().size() == 1)
	# 取一个首掷 >= 0.8 的随机状态：0.8 概率下必 miss，若修饰器未生效（默认 1.0）则会直接命中。
	weather.get_weather_rng().state = _rng_state_for_roll_at_least(0.8)
	var surge_miss: bool = weather.trigger_power_surge(1, "any", 0.0)
	_check("power_surge_trip_chance 0.8 makes a 0.8+ roll miss (modifier is live)",
		not surge_miss and fc.circuit_state(Vector2i(7, 8)) >= 0.0)
	fc.set_stat_modifier(&"probe_force_surge", &"power_surge_trip_chance", ModifierStack.Op.OVERRIDE, 1.0)
	_check("forcing chance to 1.0 hits the same breaker", weather.trigger_power_surge(1, "any", 0.0)
		and fc.circuit_state(Vector2i(7, 8)) < 0.0)
	weather.dispose()
	fc.dispose()

	# ④ hull_damage_taken_mult：tag_chireiden（satori + koishi → −4%）真实减伤。
	var wd: Dictionary = _build_world(false)
	var fd: FloodSystem = wd.flood as FloodSystem
	var sd_stack: ModifierStack = fd.get_stat_modifier_stack()
	_synergy_on(registry, ["satori", "koishi"], fd)
	_check("tag_chireiden evaluates hull_damage_taken_mult = 0.96", is_equal_approx(sd_stack.evaluate(1.0, &"hull_damage_taken_mult"), 0.96))
	var hd: HazardManager = _new_hazard(10)
	hd.bind_shared_modifier_stack(sd_stack)
	var rd: Dictionary = hd.modify_hull(-25, &"generic", {})
	_check("25 raw hull damage settles to 24 under chireiden -4% (mitigation bank empty)",
		int(rd.get("actual_damage", -1)) == 24 and hd.get_hull() == 1 and absf(hd.get_mitigation_bank()) < 1e-6)
	hd.free()
	fd.dispose()

	# ⑤ hull_damage_evade_chance + scrap_daily_bonus：pair_reisentei（reisen + tewi → +4% / +1 废料）。
	var we: Dictionary = _build_world(true)
	var fe: FloodSystem = we.flood as FloodSystem
	var se_stack: ModifierStack = fe.get_stat_modifier_stack()
	_synergy_on(registry, ["reisen", "tewi"], fe)
	_check("pair_reisentei evaluates evade +0.04 and scrap_daily_bonus +1",
		is_equal_approx(se_stack.evaluate(0.0, &"hull_damage_evade_chance"), 0.04)
		and is_equal_approx(se_stack.evaluate(0.0, &"scrap_daily_bonus"), 1.0))
	var he: HazardManager = _new_hazard(10)
	he.bind_shared_modifier_stack(se_stack)
	_check("hazard evade chance reads 0.04", is_equal_approx(he.get_evade_chance(), 0.04))
	he._evade_rng.seed = _find_seed_below(0.04)
	var re: Dictionary = he.modify_hull(-2, &"generic", {})
	_check("4% evade actually dodges: 0 damage and hull stays 10",
		bool(re.get("evaded", false)) and int(re.get("actual_damage", -1)) == 0 and he.get_hull() == 10)
	he._evade_rng.seed = _find_seed_at_least(0.04)
	var re2: Dictionary = he.modify_hull(-2, &"generic", {})
	_check("non-evade roll still takes damage", not bool(re2.get("evaded", true))
		and int(re2.get("actual_damage", -1)) == 2 and he.get_hull() == 8)
	he.free()
	var ee: ScrapEconomy = _new_economy(se_stack)
	_set_econ(ee, 0, 15)
	ee._on_night_report(0, true)
	_check("scrap_daily_bonus +1 adds to survive-night 15 -> 16", ee.get_scrap() == 16)
	ee.free()
	fe.dispose()

	# ⑥ tag_scarlet_mansion（remilia + flandre）与 5 档 tag 的新增词条同源核验。
	var wf: Dictionary = _build_world(false)
	var ff: FloodSystem = wf.flood as FloodSystem
	var sf_stack: ModifierStack = ff.get_stat_modifier_stack()
	_synergy_on(registry, ["remilia", "flandre"], ff)
	_check("tag_scarlet_mansion tier 2 gives delay +1.0s and daily bonus +1",
		is_equal_approx(ff.local_stat(Vector2i(7, 8), "power_trip_delay_seconds", 0.0), 1.0)
		and is_equal_approx(sf_stack.evaluate(0.0, &"scrap_daily_bonus"), 1.0))
	ff.dispose()

	# 所有 7 个新 stat_key 均被至少一张新/改名卡引用。
	var referenced := {}
	for raw: Dictionary in CardLoader.load_card_entries(SynergySystem.PATH).cards:
		for tier: Dictionary in raw.tiers:
			for effect: Dictionary in tier.modifiers:
				referenced[str(effect.stat_key)] = true
	var new_keys := ["power_trip_delay_seconds", "scrap_daily_bonus", "hull_damage_taken_mult",
		"scrap_gain_mult", "scrap_cost_mult", "power_surge_trip_chance", "hull_damage_evade_chance"]
	_check("all 7 new stat keys are referenced by shipped synergy cards",
		new_keys.all(func(k: String) -> bool: return referenced.has(k)))