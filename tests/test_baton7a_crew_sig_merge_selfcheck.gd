extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 7A 棒专项无头自检：7 名新角色完全体 + 7 件满血专武 + 11 项审定覆盖图合流。
##
## 覆盖范围：
## - 21 名船员 / 21 份进化卡 / 7 张新登船事件卡 / 35 张新五态精灵 / 7 张新专武图 / 7 张新登船图 100% 加载；
## - playable_cast 精确 6 人（reimu, marisa, sakuya, sanae, youmu, reisen）且 27 张羁绊零休眠；
## - 7 件满血专武逐件实机（m2_sandbox）放置 + 专属船员在船，逐条断言新通道在
##   FloodSystem / HazardManager / ScrapEconomy / WeatherSystem 产生精确数值变化；
##   满血专武在船同时会触发专属船员的专武觉醒（traits 切换为进化卡 add_or_replace_traits），
##   期望值按“觉醒后光环 × 专武被动”逐件显式核算（如咲夜泵效 1.12×1.12、帕秋莉阈值 65→90）；
## - 5 项高危禁覆文件 + 11 项审定覆盖图指纹完好。
##
## 用法：godot --headless --path <项目目录> res://tests/test_baton7a_crew_sig_merge_selfcheck.tscn

const GAME := preload("res://scenes/m2_sandbox.tscn")

const NEW_IDS: Array[String] = ["alice", "koakuma", "meiling", "patchouli", "sakuya", "tewi", "utsuho"]
const POSES: Array[String] = ["idle", "walk", "work", "panic", "bail"]
const WEAPON_ORDER: Array[String] = ["meiling", "sakuya", "alice", "utsuho", "patchouli", "koakuma", "tewi"]
const WEAPON_BLOCK := {
	"meiling": "meiling_gate_bench_2x1",
	"sakuya": "sakuya_chrono_clock_1x2",
	"alice": "alice_doll_rack_1x2",
	"utsuho": "utsuho_solar_furnace_2x2",
	"patchouli": "patchouli_grimoire_altar_2x2",
	"koakuma": "koakuma_book_trolley_2x1",
	"tewi": "tewi_lucky_chest_1x1",
}
const WEAPON_SIZE := {
	"meiling_gate_bench_2x1": [2, 1],
	"sakuya_chrono_clock_1x2": [1, 2],
	"alice_doll_rack_1x2": [1, 2],
	"utsuho_solar_furnace_2x2": [2, 2],
	"patchouli_grimoire_altar_2x2": [2, 2],
	"koakuma_book_trolley_2x1": [2, 1],
	"tewi_lucky_chest_1x1": [1, 1],
}
const EXPECTED_NAMES := {
	"alice": "爱丽丝·玛格特罗伊德",
	"koakuma": "小恶魔",
	"meiling": "红美铃",
	"patchouli": "帕秋莉·诺蕾姬",
	"sakuya": "十六夜咲夜",
	"tewi": "因幡帝",
	"utsuho": "灵乌路空",
}
const EXPECTED_TAGS := {
	"alice": ["three_witches", "perfect_cherry_blossom"],
	"koakuma": ["scarlet_mist", "scarlet_mansion", "scarlet_library"],
	"meiling": ["scarlet_mist", "scarlet_mansion"],
	"patchouli": ["scarlet_mist", "scarlet_mansion", "scarlet_library", "three_witches"],
	"sakuya": ["playable_cast", "scarlet_mist", "scarlet_mansion", "moon_stillness"],
	"tewi": ["eientei"],
	"utsuho": ["outcast_abyss", "chireiden", "sun_clamor"],
}
const EXPECTED_CAST: Array[String] = ["marisa", "reimu", "reisen", "sakuya", "sanae", "youmu"]
## 逐件专武满血 passive_modifiers 精确指纹（顺序、scope/target/stat_key/op/value/priority/floor_radius/condition）。
const EXPECTED_PASSIVES := {
	"meiling_gate_bench_2x1": [
		"compartment/flood/leak_inflow_rate/MULT/-0.2000",
		"floor/hazard/repair_seconds/MULT/-0.1500|fr0",
		"ship/flood/hull_damage_taken_mult/MULT/-0.1800",
		"ship/flood/hull_daily_first_damage_mult/OVERRIDE/0.5000|p100",
	],
	"sakuya_chrono_clock_1x2": [
		"floor/flood/pump_efficiency/MULT/0.1200|fr0",
		"ship/crew/reset_seconds/MULT/-0.3000",
		"floor/flood/power_trip_delay_seconds/ADD/4.0000|fr0",
		"ship/flood/power_auto_reset_per_day/ADD/1.0000",
	],
	"alice_doll_rack_1x2": [
		"floor/hazard/repair_seconds/MULT/-0.2000|fr0",
		"floor/flood/leak_inflow_rate/MULT/-0.1500|fr0",
		"floor/flood/pump_efficiency/MULT/0.1000|fr0|cond:same_floor_trait_count_gte:powered_pump:2",
		"ship/flood/scrap_cost_mult/MULT/-0.1500",
	],
	"utsuho_solar_furnace_2x2": [
		"ship/flood/dawn_drain_ratio/MULT/0.2500",
		"floor/flood/power_capacity_bonus/ADD/1.0000|fr1",
		"floor/flood/power_range_x_bonus/ADD/1.0000|fr1",
		"floor/flood/power_trip_delay_seconds/ADD/4.0000|fr0",
		"ship/flood/hull_damage_taken_mult/MULT/0.0500",
	],
	"patchouli_grimoire_altar_2x2": [
		"floor/flood/leak_inflow_rate/MULT/-0.1800|fr0",
		"floor/flood/power_trip_threshold_pct/ADD/15.0000|fr0",
		"floor/flood/power_range_x_bonus/ADD/1.0000|fr0",
		"ship/flood/power_surge_trip_chance/ADD/-0.2000",
	],
	"koakuma_book_trolley_2x1": [
		"floor/crew/move_speed/MULT/0.1000|fr0",
		"floor/hazard/repair_seconds/MULT/-0.1500|fr0",
		"floor/crew/reset_seconds/MULT/-0.1500|fr0",
		"ship/flood/scrap_cost_mult/MULT/-0.1200",
		"ship/flood/scrap_daily_bonus/ADD/6.0000",
	],
	"tewi_lucky_chest_1x1": [
		"ship/flood/scrap_gain_mult/MULT/0.1500",
		"ship/flood/hull_damage_evade_chance/ADD/0.2000",
		"ship/flood/hull_damage_evade_scrap_bonus/ADD/6.0000",
	],
}
## 进化卡 summary 必须与满血专武新能力同步。
const SUMMARY_KEYWORDS := {
	"alice": ["所在楼层修补耗时 -20%", "抽水泵", "建造废料消耗 -15%"],
	"koakuma": ["所在楼层移速 +10%", "日结算额外回收 +6 废料"],
	"meiling": ["所在楼层修补耗时 -15%", "船体受损 -18%", "首次受击伤害减半"],
	"patchouli": ["供电横扩 +1", "雷暴浪涌跳闸概率 -20%"],
	"sakuya": ["复电耗时 -30%", "跳闸延时缓冲 +4 秒", "自动复位 1 次"],
	"tewi": ["废料获取 +15%", "20% 概率闪避"],
	"utsuho": ["黎明排水比 +25%", "供电容量与供电横扩各 +1", "船体所受损伤 +5%"],
}
## 5 项高危文件 SHA-256，9D 仅更新两张专武玉价后的卡片指纹。
const PROTECTED_SHA := {
	"res://assets/sprites/events/evt_crew_reimu_arrival.png": "8551e5bc9c81f4648f0103439903cf334945fdc4ac782722adb5918d949aaaa0",
	"res://assets/sprites/events/special/evt_daily_satori_deck.png": "6c64c505800c8cd3be11ed0a411aab19e2571c89d4d0d1309c7d2de47e6fb75f",
	"res://assets/sprites/events/special/evt_touhou_remilia_water.png": "d0960a974cb0fd2a9e352e262a8ab131cd76c73eea15dd5cf9f9640dde32dbf0",
	"res://data/blocks/signature/cirno_fumo_icemaker_2x4.json": "a6e9027ec307736d378147e948c7a1ad656a1dd11772d47c386a2f215b11d5fd",
	"res://data/blocks/signature/marisa_broom_rack_1x2.json": "7ac58b3ad7b726ae10fd5918606bba523b07519ef55100d1a52774b8e0ad91d0",
}
## 11 项人工审定通过的同名覆盖图 SHA-256。
const OVERWRITE_SHA := {
	"res://assets/sprites/blocks/signature/remilia_parasol_stand_1x1.png": "16dade6526758f1d655674dbf14552544f25a80041f1833760b7b91fd93c1b59",
	"res://assets/sprites/blocks/signature/sanae_moriya_shrine_1x1.png": "dfc9bc453454b4725c44783f9a18e2799690ed6ff11ecfbb5a5a91ccd571a25e",
	"res://assets/sprites/crew/murasa/murasa_idle.png": "dbfe42cf15c3a6a75be0f3d63ffc81edbc82c1a0df25762688179acc97aba60c",
	"res://assets/sprites/crew/murasa/murasa_walk.png": "386252526016ed423054b7218030a38dab2e77783aa938fece5ca1daaf2263fe",
	"res://assets/sprites/crew/murasa/murasa_work.png": "e3086a754c9cb68a83422939811a93b5be95df29c2df98a3462bcadcf736ad3f",
	"res://assets/sprites/crew/murasa/murasa_panic.png": "e4ca7ab53ee809219e9ef9c40997b7099a701891131ae1c45c8158467a137fb0",
	"res://assets/sprites/crew/murasa/murasa_bail.png": "4f5b10a69f6da19ec34c3250a273fac52b755d69999dcbbe2dfbb6ee2ecd4d06",
	"res://assets/sprites/events/evt_enc_duo_satori_koishi.png": "5633820784b91eee99f32786c62220cf41ba95b45e2fa6669652939c48289d10",
	"res://assets/sprites/events/evt_enc_quartet_scarlet_komeiji.png": "2508ed8071c4a8299b97793af6ed36e745362a9bddd27fc6ec8181f9acb14628",
	"res://assets/sprites/events/evt_enc_swap_remilia_koishi.png": "3e1a27dd0446958dcfc338164ed0b79c6075d195e3dc09afb15a2b8d23a46e48",
	"res://assets/sprites/events/evt_enc_swap_satori_flandre.png": "fe61c8b672dedb57fe0d49b15d1ae4d44782a27b71d8652011c2c980379aac7b",
}

var _passed: int = 0
var _failed: int = 0

var _game: Node = null
var _crew: CrewSystem = null
var _flood: FloodSystem = null
var _hazards: HazardManager = null
var _econ: ScrapEconomy = null
var _weather: WeatherSystem = null
var _ops: M2DeckOps = null
var _grid: GridModel = null
var _ctl: BuildController = null
var _paths: Array[String] = []
var _hull_saved: int = -1
var _hull_max_saved: int = -1


func _ready() -> void:
	if get_tree().root.get_node_or_null("EventBus") == null:
		printerr("缺少 EventBus Autoload，无法自检")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1280, 720)
	_test_crew_cards_and_tags()
	_test_evolution_cards()
	_test_arrival_cards()
	_test_manifest_and_sprites()
	_test_signature_cards()
	_test_hashes_and_guard_files()
	await _test_weapons_live()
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
	for path: String in _paths:
		for candidate: String in [path, path + "_gallery.json", path + ".debug"]:
			if FileAccess.file_exists(candidate):
				DirAccess.remove_absolute(candidate)
	_paths.clear()


# —— 1. 21 张船员卡 / 全名 / 27 羁绊 tags 规范 ——

func _test_crew_cards_and_tags() -> void:
	print("[7A.1 21 名船员卡 / 全名 / 27 羁绊 tags 规范 / playable_cast 6 人]")
	var registry := CrewCardRegistry.new()
	var loaded: bool = registry.load_from_file()
	_check("crew registry loads 21 cards from res://data/crew with zero errors",
		loaded and registry.get_loaded_files().size() == Baseline.count("crews") and registry.get_card_count() == Baseline.count("crews")
		and registry.get_last_load_errors().is_empty())
	for id: String in Baseline.crew_ids():
		_check("crew card exists: " + id, registry.has_card(StringName(id)))
	for id: String in NEW_IDS:
		var card: Dictionary = registry.get_card(StringName(id))
		_check("%s full name %s" % [id, EXPECTED_NAMES[id]], str(card.get("name", "")) == EXPECTED_NAMES[id])
		_check("%s tags exactly %s" % [id, str(EXPECTED_TAGS[id])], card.get("tags", []) == EXPECTED_TAGS[id])
		_check("%s art_key resolves to 5 pose sprites" % id, _all_poses_exist(str(card.get("art_key", ""))))
	var cast_ids: Array[String] = []
	for card: Dictionary in registry.get_all_cards():
		if (card.get("tags", []) as Array).has("playable_cast"):
			cast_ids.append(str(card.id))
	cast_ids.sort()
	_check("playable_cast is exactly the 6 named captains", cast_ids == EXPECTED_CAST)
	_check("alice is stripped of playable_cast", not cast_ids.has("alice"))
	_check("sakuya keeps playable_cast", cast_ids.has("sakuya"))


func _all_poses_exist(art_key: String) -> bool:
	if art_key == "":
		return false
	for pose: String in POSES:
		if not FileAccess.file_exists("res://assets/sprites/crew/%s/%s_%s.png" % [art_key, art_key, pose]):
			return false
	return true


# —— 2. 21 份进化卡 + summary 与满血专武同步 ——

func _test_evolution_cards() -> void:
	print("[7A.2 21 份进化卡加载 + 7 份新进化 summary 与满血专武一致]")
	var forms := CrewForms.new()
	_check("CrewForms loads and validates all 21 evolution cards",
		forms.load_cards("res://data/crew_evolutions") and forms.cards.size() == Baseline.count("evolutions"))
	for id: String in Baseline.crew_ids():
		_check("evolution card exists: " + id, forms.cards.has(StringName(id)))
	for id: String in NEW_IDS:
		var spec: Dictionary = forms.cards.get(StringName(id), {}) as Dictionary
		var block_id: String = WEAPON_BLOCK[id]
		_check("%s evolution requires %s" % [id, block_id], str(spec.get("required_block_id", "")) == block_id)
		_check("%s evolution keeps non-empty personal trait chips" % id,
			not str(spec.get("evolution_name", "")).is_empty()
			and (spec.get("add_or_replace_traits", []) as Array).size() > 0)
		var summary: String = str(spec.get("evolution_summary", ""))
		var missing: Array[String] = []
		for keyword: String in SUMMARY_KEYWORDS[id]:
			if not summary.contains(keyword):
				missing.append(keyword)
		_check("%s evolution_summary matches full-hp weapon (missing: %s)" % [id, str(missing)], missing.is_empty())


# —— 3. 7 张新登船事件卡 + 7 张登船插图 ——

func _test_arrival_cards() -> void:
	print("[7A.3 7 张新登船事件卡 / 7 张登船插图 / 事件注册表 235 卡（23a 访客合流后）]")
	var registry := EventCardRegistry.new()
	# 25d 授权同步：合入 25a/25c 后 218 包 / 319 卡 / 301 插图。
	_check("event registry loads 218 packs / 319 cards with zero errors",
		registry.load_from_file() and registry.get_loaded_files().size() == Baseline.count("events_files")
		and registry.get_card_count() == Baseline.count("events_cards") and registry.get_last_load_errors().is_empty())
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	var modal := EventModal.new()
	add_child(modal)
	modal.setup()
	var index: Dictionary = modal.rebuild_illustration_index()
	_check("illustration index has 658 unique entries", index.size() == Baseline.count("manifest_event_illustrations")
		and modal.get_illustration_duplicates().is_empty())
	for id: String in NEW_IDS:
		var pack_path := "res://data/events/milestone/crew_unlock/%s.json" % id
		_check("%s.json staged under milestone/crew_unlock" % id, FileAccess.file_exists(pack_path))
		var card: Dictionary = registry.get_card(StringName("milestone_recruit_" + id))
		var ill_key := "evt_crew_%s_arrival" % id
		var ill_path := "res://assets/sprites/events/%s.png" % ill_key
		_check("%s arrival card registered as milestone_recruit_%s" % [id, id],
			not card.is_empty() and str(card.get("id", "")) == "milestone_recruit_" + id
			and str(card.get("pool", "")) == "milestone")
		_check("%s arrival card speaker / illustration key" % id,
			str(card.get("speaker_card_id", "")) == id and str(card.get("illustration_key", "")) == ill_key)
		_check("%s arrival card has 3 options and onboard gate" % id, _arrival_shape_ok(card, id))
		_check("%s manifest event_illustrations declares %s" % [id, ill_key],
			str(manifest.event_illustrations.get(ill_key, "")) == ill_path)
		_check("%s EventModal index resolves %s" % [id, ill_key], str(index.get(ill_key, "")) == ill_path)
		var tex: Texture2D = load(ill_path) as Texture2D if ResourceLoader.exists(ill_path) else null
		_check("%s arrival illustration loads at 800x450" % id, tex != null and tex.get_size() == Vector2(800, 450))
	modal.free()


func _arrival_shape_ok(card: Dictionary, id: String) -> bool:
	if card.is_empty():
		return false
	var options: Array = card.get("options", []) as Array
	if options.size() != 3:
		return false
	var gate_found: bool = false
	for cond: Dictionary in card.get("conditions", []) as Array:
		if str(cond.get("type", "")) == "crew_not_onboard" and str((cond.get("params", {}) as Dictionary).get("card_id", "")) == id:
			gate_found = true
	var recruit_id := "recruit_" + id
	var recruits_owner: bool = false
	var first_id: String = str((options[0] as Dictionary).get("id", ""))
	for option: Dictionary in options:
		if str(option.get("id", "")) == recruit_id:
			var effects: Array = option.get("effects", []) as Array
			for e: Dictionary in effects:
				if str(e.get("type", "")) == "recruit_crew" and str((e.get("params", {}) as Dictionary).get("card_id", "")) == id:
					recruits_owner = true
	return gate_found and recruits_owner and first_id == recruit_id


# —— 4. art_manifest / 35 张五态精灵 / 7 张专武图 ——

func _test_manifest_and_sprites() -> void:
	print("[7A.4 art_manifest 163 sprites / 217 illustrations / 35 五态 + 7 专武贴图]")
	var manifest := ConfigLoader.load_dict("res://data/art_manifest.json")
	_check("manifest sprites count 247 (163 + 70 crew + 14 weapons)", manifest.sprites.size() == Baseline.count("manifest_sprites"))
	_check("manifest event_illustrations count 658 (+14 new arrivals)", manifest.event_illustrations.size() == Baseline.count("manifest_event_illustrations"))
	var lib := CrewArtLibrary.new()
	var loaded: int = lib.load_from_manifest()
	_check("CrewArtLibrary loads all 163 manifest sprites without duplicate warnings",
		loaded == Baseline.count("manifest_sprites") and lib.get_entry_count() == Baseline.count("manifest_sprites") and lib.get_duplicate_warnings().is_empty())
	_check("domain index holds 25 entries (12 legacy + art_frame_2x1 + 12 fortress sprites)", lib.get_domain_entry_count() == 25)
	for id: String in NEW_IDS:
		for pose: String in POSES:
			var key := "%s_%s" % [id, pose]
			var entry: Dictionary = manifest.sprites.get(key, {}) as Dictionary
			var tex_path := "res://assets/sprites/crew/%s/%s.png" % [id, key]
			var span: Array = entry.get("grid_span", []) as Array
			var tex: Texture2D = lib.get_texture(key)
			var pixels: Image = tex.get_image() if tex != null else null
			_check("crew sprite %s registered 1x1 bottom_center" % key,
				str(entry.get("texture", "")) == tex_path and span.size() == 2
				and int(span[0]) == 1 and int(span[1]) == 1
				and str(entry.get("anchor", "")) == "bottom_center")
			_check("crew sprite %s loads 128x128 with visible pixels" % key,
				tex != null and tex.get_size() == Vector2(128, 128)
				and pixels != null and pixels.get_used_rect().has_area())
	for id: String in NEW_IDS:
		var block_id: String = WEAPON_BLOCK[id]
		var size_arr: Array = WEAPON_SIZE[block_id] as Array
		var entry: Dictionary = manifest.sprites.get(block_id, {}) as Dictionary
		var tex_path := "res://assets/sprites/blocks/signature/%s.png" % block_id
		var tex: Texture2D = lib.get_texture(block_id)
		var span: Array = entry.get("grid_span", []) as Array
		_check("weapon sprite %s manifest grid_span [%d,%d]" % [block_id, size_arr[0], size_arr[1]],
			str(entry.get("texture", "")) == tex_path and span.size() == 2
			and int(span[0]) == int(size_arr[0]) and int(span[1]) == int(size_arr[1]))
		_check("weapon sprite %s loads at %dx%d" % [block_id, int(size_arr[0]) * 128, int(size_arr[1]) * 128],
			tex != null and tex.get_size() == Vector2(int(size_arr[0]) * 128, int(size_arr[1]) * 128))


# —— 5. 21 张专武卡（7 张满血） ——

func _test_signature_cards() -> void:
	print("[7A.5 21 张专武卡 + 7 件满血 passive_modifiers / description 核验]")
	var entries := CardLoader.load_card_entries(BlockCatalog.SIGNATURE_DIR)
	_check("signature dir loads 35 cards with zero errors", entries.errors.is_empty() and entries.cards.size() == Baseline.count("crews"))
	var cfg: Dictionary = ConfigLoader.load_dict("res://data/m2_config.json")
	var data: Dictionary = BlockCatalog.furniture_data()
	var extras: Array = (cfg.get("blocks_extra", []) as Array).duplicate()
	extras.append_array(data.get("milestone_blocks", []) as Array)
	var catalog: Dictionary = BlockCatalog.load_all(ConfigLoader.BLOCKS_DATA_PATH, cfg.get("blocks", {}) as Dictionary, extras)
	var owner_names := {"alice": "爱丽丝", "koakuma": "小恶魔", "meiling": "红美铃", "patchouli": "帕秋莉", "sakuya": "十六夜咲夜", "tewi": "因幡帝", "utsuho": "灵乌路空"}
	for id: String in NEW_IDS:
		var block_id: String = WEAPON_BLOCK[id]
		var def: BlockDefinition = catalog.get(StringName(block_id)) as BlockDefinition
		_check("%s parses into a signature definition" % block_id, def != null)
		if def == null:
			continue
		var size_arr: Array = WEAPON_SIZE[block_id] as Array
		_check("%s owner=%s size=%dx%d passable build_tab=special" % [block_id, id, size_arr[0], size_arr[1]],
			def.owner_crew_id == StringName(id) and def.size == Vector2i(int(size_arr[0]), int(size_arr[1]))
			and def.passable and def.build_tab == "special" and def.art_key == block_id)
		_check("%s description carries full-hp effect text" % block_id,
			def.description.contains("需%s在船" % owner_names[id]) and def.description.contains("每船限 1 座"))
		var raw: Dictionary = _find_card_raw(entries.cards, block_id)
		var mods: Array = raw.get("passive_modifiers", []) as Array
		var sigs: Array[String] = []
		for mod: Dictionary in mods:
			sigs.append(_passive_sig(mod))
		var expected: Array = EXPECTED_PASSIVES[block_id] as Array
		_check("%s full-hp passive_modifiers signature matches (%d entries)" % [block_id, expected.size()],
			sigs == expected)


func _find_card_raw(cards: Array, block_id: String) -> Dictionary:
	for raw: Dictionary in cards:
		if str(raw.get("id", "")) == block_id:
			return raw
	return {}


static func _passive_sig(mod: Dictionary) -> String:
	var sig := "%s/%s/%s/%s/%.4f" % [
		str(mod.get("scope", "")), str(mod.get("target", "")), str(mod.get("stat_key", "")),
		str(mod.get("op", "")), float(mod.get("value", 0.0)),
	]
	if mod.has("priority"):
		sig += "|p%d" % int(mod.priority)
	if mod.has("floor_radius"):
		sig += "|fr%d" % int(mod.floor_radius)
	if mod.has("condition"):
		var cond: Dictionary = mod.condition as Dictionary
		sig += "|cond:%s:%s:%d" % [str(cond.get("type", "")), str(cond.get("trait", "")), int(cond.get("min", 0))]
	return sig


# —— 6. 指纹：5 项高危禁覆 + 11 项审定覆盖图 ——

func _test_hashes_and_guard_files() -> void:
	print("[7A.6 5 项高危禁覆文件指纹 + 11 项审定覆盖图指纹]")
	for path: String in PROTECTED_SHA:
		_check("protected file intact: " + path, FileAccess.get_sha256(path) == PROTECTED_SHA[path])
	var cirno: Dictionary = ConfigLoader.load_dict("res://data/blocks/signature/cirno_fumo_icemaker_2x4.json")
	var marisa: Dictionary = ConfigLoader.load_dict("res://data/blocks/signature/marisa_broom_rack_1x2.json")
	var cirno_cards: Array = cirno.get("cards", []) as Array
	var marisa_cards: Array = marisa.get("cards", []) as Array
	var cirno_card: Dictionary = cirno_cards[0] as Dictionary if not cirno_cards.is_empty() else {}
	var marisa_card: Dictionary = marisa_cards[0] as Dictionary if not marisa_cards.is_empty() else {}
	_check("cirno_fumo_icemaker_2x4.json key fields intact",
		str(cirno_card.get("id", "")) == "cirno_fumo_icemaker_2x4" and str(cirno_card.get("required_crew_onboard", "")) == "cirno"
		and (cirno_card.get("passive_modifiers", []) as Array).size() == 2)
	_check("marisa_broom_rack_1x2.json key fields intact",
		str(marisa_card.get("id", "")) == "marisa_broom_rack_1x2" and str(marisa_card.get("required_crew_onboard", "")) == "marisa"
		and (marisa_card.get("passive_modifiers", []) as Array).size() == 2)
	for path: String in OVERWRITE_SHA:
		_check("approved overwrite hash: " + path, FileAccess.get_sha256(path) == OVERWRITE_SHA[path])


# —— 7. 七件满血专武实机通道核验 ——

func _spawn_sandbox() -> void:
	var base: String = OS.get_temp_dir().path_join("touhouark_7a_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_paths.append(base)
	_game = GAME.instantiate()
	_game.formal_save_path = base + ".json"
	_game.artwork_gallery_path = base + "_gallery.json"
	_game.launch_seed = 7127
	_game.set_auto_day_events_enabled(false)
	add_child(_game)
	await get_tree().process_frame
	await get_tree().process_frame
	_crew = _game._crew as CrewSystem
	_flood = _game._flood as FloodSystem
	_hazards = _game._hazards as HazardManager
	_econ = _game._economy as ScrapEconomy
	_weather = _game._weather as WeatherSystem
	_ops = _game._ops as M2DeckOps
	_grid = _game._grid as GridModel
	_ctl = _game._controller as BuildController
	# 第 16 棒：首同伴槽门槛 0 -> 6 列，先扩建至 6 列再解锁并招募专武归属角色。
	_ops.apply_expand_deck(0, 3)
	_ops.apply_expand_deck(0, 8)
	_crew.unlock_all_slots()
	_econ.add_scrap(900, ScrapEconomy.REASON_EVENT)
	_econ.add_spirit_jade(40, ScrapEconomy.REASON_EVENT)


func _test_weapons_live() -> void:
	print("[7A.7 27 羁绊零休眠 + 7 件满血专武实机通道核验]")
	await _spawn_sandbox()
	_snapshot_hazard_state()
	_test_synergy_activation()
	_ctl.set_mode(BuildController.BuildMode.FURNITURE)
	for id: String in WEAPON_ORDER:
		var block_id := StringName(WEAPON_BLOCK[id])
		var block_name: String = String(block_id)
		var candidates: Array[Vector2i] = _candidate_floor_cells()
		_ctl.select_block(block_id)
		_check("%s: owner gate blocks placement while %s is not aboard" % [block_name, id],
			not candidates.is_empty() and not _ctl.place_at(candidates[0]))
		_check("recruit owner %s" % id, _crew.recruit_companion(StringName(id)))
		_dismiss_blueprints()
		var cell: Vector2i = _find_cell(block_id)
		_check("%s: valid placement cell found" % block_name, cell.x >= 0)
		if cell.x >= 0:
			match id:
				"meiling": _audit_meiling(cell)
				"sakuya": _audit_sakuya(cell)
				"alice": _audit_alice(cell)
				"utsuho": _audit_utsuho(cell)
				"patchouli": _audit_patchouli(cell)
				"koakuma": _audit_koakuma(cell)
				"tewi": _audit_tewi(cell)
		_restore_hazard_state()
		_reset_power_and_water()
		_check("dismiss owner %s after removing the weapon" % id, _crew.dismiss_companion(StringName(id)))
		_dismiss_blueprints()
	_reset_power_and_water()
	_game.free()
	_game = null


func _test_synergy_activation() -> void:
	var registry: CrewCardRegistry = _crew.get_registry()
	var synergy := SynergySystem.new()
	_check("47 synergy cards load", synergy.load_cards() and synergy.cards.size() == Baseline.count("synergies") and synergy.labels.size() == Baseline.count("tag"))
	synergy.rebuild(registry, Baseline.crew_ids(), _flood, _ops.physics, true)
	var inactive: Array[String] = []
	for item: Dictionary in synergy.badges:
		if not bool(item.get("active", false)):
			inactive.append(str(item.get("id", "")))
	_check("all 27 synergies are active and matchable with the merged 21-crew roster (dormant: %s)" % str(inactive),
		synergy.badges.size() == Baseline.count("synergies") and inactive.is_empty())
	synergy.clear_effects()
	_flood.mark_power_distribution_dirty()
	_flood.flush_power_distribution_if_dirty()
	var counts := {}
	for card: Dictionary in registry.get_all_cards():
		for tag: String in (card.get("tags", []) as Array):
			counts[tag] = int(counts.get(tag, 0)) + 1
	_check("merged faction tag rosters: three_witches 3 / scarlet_mansion 6 / scarlet_library 2 / eientei 2 / chireiden 4 / outcast_abyss 7",
		int(counts.get("three_witches", 0)) == 3 and int(counts.get("scarlet_mansion", 0)) == 6
		and int(counts.get("scarlet_library", 0)) == 2 and int(counts.get("eientei", 0)) == 2
		and int(counts.get("chireiden", 0)) == 4 and int(counts.get("outcast_abyss", 0)) == 7
		and int(counts.get("playable_cast", 0)) == 6)


func _dismiss_blueprints() -> void:
	var guard: int = 0
	while _game.blueprints.visible and guard < 8:
		guard += 1
		_game.blueprints.confirm.pressed.emit()


func _breaker_cell() -> Vector2i:
	var sources: Array = _flood.get_sources().keys()
	return sources[0] as Vector2i if not sources.is_empty() else Vector2i(7, 8)


func _candidate_floor_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for deck: M2DeckOps.DeckInfo in _ops.get_decks():
		for x: int in _ops.get_built_columns(deck.index):
			var cell := Vector2i(x, deck.floor_row)
			if not _grid.is_occupied(cell) and _ctl.get_preview_state(cell).state != BuildController.PreviewState.NO_SCRAP:
				cells.append(cell)
	return cells


func _find_cell(block_id: StringName) -> Vector2i:
	_ctl.select_block(block_id)
	for deck: M2DeckOps.DeckInfo in _ops.get_decks():
		for x: int in _ops.get_built_columns(deck.index):
			var cell := Vector2i(x, deck.floor_row)
			if _grid.is_occupied(cell):
				continue
			if _ctl.get_preview_state(cell).state == BuildController.PreviewState.OK:
				return cell
	return Vector2i(-1, -1)


func _snapshot_hazard_state() -> void:
	_hull_saved = _hazards.get_hull()
	_hull_max_saved = _hazards.get_hull_max()


func _restore_hazard_state() -> void:
	if _hazards == null:
		return
	if _hull_saved > 0:
		_hazards._hull_max = _hull_max_saved
		_hazards._hull = mini(_hull_saved, _hull_max_saved)
	_hazards._survived = true
	_hazards._daily_first_damage_used = false
	_hazards._mitigation_bank = 0.0


func _arm_hazard_probe(hull_points: int) -> void:
	_hazards._hull_max = hull_points
	_hazards._hull = hull_points
	_hazards._survived = true
	_hazards._daily_first_damage_used = false
	_hazards._mitigation_bank = 0.0


func _reset_power_and_water() -> void:
	if _flood == null:
		return
	_flood.drain_all()
	_flood._circuits.clear()
	_flood._trip_delay_timers.clear()
	_flood._trip_delay_decrement_step.clear()
	_flood._auto_reset_used_today = 0
	_flood._auto_reset_step_guard.clear()
	_flood._overload_buffer_timer = 0.0
	_flood._is_power_tripped = false
	_flood.set_phase(GameCycle.Phase.DAY)
	_flood._distribute()


# —— 7.1 红美铃 · 红魔门番镇浪练功台 ——

func _audit_meiling(cell: Vector2i) -> void:
	var block := &"meiling_gate_bench_2x1"
	var comp: FloodSystem.Compartment = _flood.get_compartment_at(cell)
	var trip_before: float = _flood.get_compartment_effective_power_trip_threshold_pct(comp.id, cell)
	var leak_before: float = _flood.get_compartment_effective_leak_inflow_rate(comp.id, cell)
	var repair_before: float = _hazards.repair_seconds_at(cell)
	var repair_upper_before: float = _hazards.repair_seconds_at(Vector2i(6, 6))
	var taken_before: float = _hazards.shared_eval(1.0, &"hull_damage_taken_mult")
	var first_before: float = _hazards.shared_eval(1.0, &"hull_daily_first_damage_mult")
	_ctl.select_block(block)
	_check("meiling: gate bench placed on ship", _ctl.place_at(cell))
	# 专武在船触发红美铃 traits 觉醒（分舱漏水光环 -10%、跳闸阈值光环 +8 → +14），
	# 再叠加练功台分舱漏水 -20%：2.5 × (1 - 0.10 - 0.20) = 1.75（ModifierStack 的 MULT 同键加和）。
	_check("meiling: compartment leak_inflow_rate -20% (2.5 x 0.70 = 1.75 with awakened -10% aura)",
		is_equal_approx(leak_before, 2.5)
		and is_equal_approx(_flood.get_compartment_effective_leak_inflow_rate(comp.id, cell), leak_before * 0.7))
	_check("meiling: signature awakening raises own trip-threshold aura +8 -> +14",
		is_equal_approx(_flood.get_compartment_effective_power_trip_threshold_pct(comp.id, cell), trip_before + 6.0))
	_check("meiling: floor hazard repair_seconds -15% (own deck only)",
		is_equal_approx(_hazards.repair_seconds_at(cell), repair_before * 0.85)
		and is_equal_approx(_hazards.repair_seconds_at(Vector2i(6, 6)), repair_upper_before))
	_check("meiling: ship hull_damage_taken_mult x0.82",
		is_equal_approx(_hazards.shared_eval(1.0, &"hull_damage_taken_mult"), taken_before * 0.82))
	_check("meiling: ship hull_daily_first_damage_mult OVERRIDE 0.5 (was %s)" % str(first_before),
		is_equal_approx(_hazards.shared_eval(1.0, &"hull_daily_first_damage_mult"), 0.5) and is_equal_approx(first_before, 1.0))
	_arm_hazard_probe(50)
	var first: Dictionary = _hazards.modify_hull(-10, &"generic", {})
	_check("meiling: daily first hit 10 -> 5 (halved)",
		bool(first.get("first_shield_used", false)) and int(first.get("actual_damage", -1)) == 5 and _hazards.get_hull() == 45)
	var second: Dictionary = _hazards.modify_hull(-10, &"generic", {})
	_check("meiling: second hit 10 settles to 8 via -18% mitigation (bank 0.7)",
		int(second.get("actual_damage", -1)) == 8 and _hazards.get_hull() == 37
		and is_equal_approx(_hazards.get_mitigation_bank(), 0.7))
	_restore_hazard_state()
	_check("meiling: gate bench removed", _ctl.remove_at(cell))
	_check("meiling: all four channels rolled back",
		is_equal_approx(_flood.get_compartment_effective_leak_inflow_rate(comp.id, cell), leak_before)
		and is_equal_approx(_flood.get_compartment_effective_power_trip_threshold_pct(comp.id, cell), trip_before)
		and is_equal_approx(_hazards.repair_seconds_at(cell), repair_before)
		and is_equal_approx(_hazards.shared_eval(1.0, &"hull_damage_taken_mult"), taken_before)
		and is_equal_approx(_hazards.shared_eval(1.0, &"hull_daily_first_damage_mult"), first_before))


# —— 7.2 十六夜咲夜 · 银时停摆钟柜 ——

func _audit_sakuya(cell: Vector2i) -> void:
	var block := &"sakuya_chrono_clock_1x2"
	var breaker: Vector2i = _breaker_cell()
	var comp: FloodSystem.Compartment = _flood.get_compartment_at(cell)
	var pump_cell := Vector2i(6, 8)
	var pump_before: float = _flood.get_compartment_pump_efficiency_multiplier(comp.id, pump_cell)
	var reset_before: float = _flood.local_stat(pump_cell, "crew.reset_seconds", 2.4)
	var delay_before: float = _flood._power_trip_delay_seconds_at(breaker)
	var quota_before: int = _flood._get_auto_reset_quota()
	_ctl.select_block(block)
	_check("sakuya: chrono clock placed on ship", _ctl.place_at(cell))
	# 专武在船触发咲夜 traits 觉醒：泵效光环由 MULT -0.10（0.9）换成 MULT +0.12（1.12），
	# 与钟柜楼层 +12%（1.12）相乘：1.12 × 1.12 = 1.2544。
	_check("sakuya: floor pump_efficiency +12% stacks with awakened +12% aura (1.12 x 1.12 = 1.2544)",
		is_equal_approx(pump_before, 0.9)
		and is_equal_approx(_flood.get_compartment_pump_efficiency_multiplier(comp.id, pump_cell), 1.12 * 1.12))
	_check("sakuya: ship crew.reset_seconds -30% (2.4s -> 1.68s)",
		is_equal_approx(_flood.local_stat(pump_cell, "crew.reset_seconds", 2.4), reset_before * 0.7)
		and is_equal_approx(CrewTraits.reset_seconds(null, pump_cell, _flood, 2.4), maxf(reset_before * 0.7, 0.5)))
	_check("sakuya: floor power_trip_delay_seconds +4s at deck-0 breaker",
		is_equal_approx(_flood._power_trip_delay_seconds_at(breaker), delay_before + 4.0))
	_check("sakuya: ship power_auto_reset_per_day +1",
		_flood._get_auto_reset_quota() == quota_before + 1 and quota_before == 0)
	# 实机跳闸延时：4s 缓冲逐帧扣减，水位仍高时不提前跳闸。
	# 觉醒后的咲夜带 power_guardian（work 光环：船内分舱跳闸阈值 +8 -> 73%），故注水 80% 以越过阈值。
	_flood.set_phase(GameCycle.Phase.NIGHT)
	_flood.set_level_at(Vector2i(5, 8), 80.0)
	_check("sakuya: awakened power_guardian raises trip threshold to 73% before flooding at 80%",
		is_equal_approx(_flood.get_compartment_effective_power_trip_threshold_pct(comp.id, Vector2i(5, 8)), 73.0))
	_flood.advance(3.0)
	_check("sakuya: 3.0s elapsed of 4s buffer -> still powered, timer 1.0s",
		not _flood.is_power_tripped() and _flood.circuit_state(breaker) >= 0.0
		and is_equal_approx(float(_flood._trip_delay_timers.get(breaker, 0.0)), 1.0))
	_flood.advance(0.5)
	_check("sakuya: 3.5s elapsed -> timer 0.5s, still not tripped",
		not _flood.is_power_tripped() and is_equal_approx(float(_flood._trip_delay_timers.get(breaker, 0.0)), 0.5))
	_flood.advance(0.4)
	_check("sakuya: 3.9s elapsed -> timer 0.1s, still not tripped",
		not _flood.is_power_tripped() and is_equal_approx(float(_flood._trip_delay_timers.get(breaker, 0.0)), 0.1))
	_flood.advance(0.2)
	_check("sakuya: 4s buffer exhausted -> first fault consumed by +1 daily auto-reset",
		_flood._auto_reset_used_today == 1 and _flood.was_last_breaker_reset_auto()
		and not _flood.is_power_tripped() and _flood.circuit_state(breaker) > 0.0)
	# 清掉过载保护缓冲，模拟当日额度已耗尽后的第二次过阈值：仍需再等满 4s 才真正跳闸。
	_flood._circuits.clear()
	_flood._overload_buffer_timer = 0.0
	_flood._distribute()
	_flood.advance(3.0)
	_check("sakuya: second over-threshold step re-arms the 4s buffer",
		not _flood.is_power_tripped() and is_equal_approx(float(_flood._trip_delay_timers.get(breaker, 0.0)), 1.0))
	_flood.advance(1.2)
	_check("sakuya: buffer exhausted with no auto-reset left -> breaker finally trips",
		_flood.is_power_tripped() and _flood.circuit_state(breaker) < 0.0)
	_reset_power_and_water()
	_check("sakuya: chrono clock removed", _ctl.remove_at(cell))
	_check("sakuya: all four channels rolled back",
		is_equal_approx(_flood.get_compartment_pump_efficiency_multiplier(comp.id, pump_cell), pump_before)
		and is_equal_approx(_flood.local_stat(pump_cell, "crew.reset_seconds", 2.4), reset_before)
		and is_equal_approx(_flood._power_trip_delay_seconds_at(breaker), delay_before)
		and _flood._get_auto_reset_quota() == quota_before)


# —— 7.3 爱丽丝 · 七色傀儡工坊架 ——

func _audit_alice(cell: Vector2i) -> void:
	var block := &"alice_doll_rack_1x2"
	var partition_ok: bool = _ops.apply_build_partition(Vector2i(6, 8))
	_check("alice: partition at (6,8) splits deck 0 into left/right compartments", partition_ok)
	var comp: FloodSystem.Compartment = _flood.get_compartment_at(cell)
	var right_cell := Vector2i(6, 8)
	var right_comp: FloodSystem.Compartment = _flood.get_compartment_at(right_cell)
	_check("alice: two distinct deck-0 compartments exist",
		comp != null and right_comp != null and comp.id != right_comp.id)
	if comp == null or right_comp == null:
		return
	# 把爱丽丝固定在左舱，泵效探针读取不含她光环的右舱楼层修正。
	_check("alice: relocate alice into left compartment for an aura-free right probe",
		_crew.place_companion_at(&"alice", Vector2i(5, 8)))
	var base_leak: float = _flood.get_effective_leak_inflow_rate()
	var leak_before: float = _flood.get_compartment_effective_leak_inflow_rate(comp.id, cell)
	var repair_before: float = _hazards.repair_seconds_at(cell)
	var pump_right_before: float = _flood.get_compartment_pump_efficiency_multiplier(right_comp.id, right_cell)
	var cost_eval_before: float = _econ.shared_eval(1.0, &"scrap_cost_mult")
	_ctl.select_block(block)
	_check("alice: doll rack placed", _ctl.place_at(cell))
	_check("alice: floor hazard repair_seconds -20%",
		is_equal_approx(_hazards.repair_seconds_at(cell), repair_before * 0.8))
	# 专武在船触发爱丽丝觉醒（漏水光环 -8% → -18%），叠加工坊架楼层 -15%：
	# 2.5 × 0.85（楼层） × 0.82（觉醒光环） = 1.7425。
	_check("alice: floor leak_inflow_rate -15% stacks with awakened -18% aura (2.5 x 0.85 x 0.82 = 1.7425)",
		is_equal_approx(leak_before, base_leak * 0.92)
		and is_equal_approx(_flood.get_compartment_effective_leak_inflow_rate(comp.id, cell), base_leak * 0.85 * 0.82))
	_check("alice: 0 pumps on deck 0 -> conditional pump +10% inactive",
		is_equal_approx(_flood.get_compartment_pump_efficiency_multiplier(right_comp.id, right_cell), pump_right_before))
	_check("alice: ship scrap_cost_mult -15% (quote 100 -> 85%)",
		is_equal_approx(_econ.shared_eval(1.0, &"scrap_cost_mult"), cost_eval_before * 0.85)
		and _econ.quote_build_cost(100) == roundi(100.0 * cost_eval_before * 0.85))
	var pump_block: StringName = FloodSystem.PUMP_BLOCK_ID
	_ctl.select_block(pump_block)
	var p1: Vector2i = _find_cell(pump_block)
	_check("alice: 1st pump placed on deck 0 (left compartment)", p1.x >= 0 and _ctl.place_at(p1))
	_check("alice: 1 pump on the same floor still does NOT trigger the +10% pump bonus",
		is_equal_approx(_flood.get_compartment_pump_efficiency_multiplier(right_comp.id, right_cell), pump_right_before)
		and is_equal_approx(_flood._pump_modifiers.evaluate(1.0, FloodSystem.floor_stat_key(&"pump_efficiency", 0)), 1.0))
	var p2: Vector2i = _find_cell(pump_block)
	_check("alice: 2nd pump placed on deck 0 (right compartment)", p2.x >= 0 and p2 != p1 and _ctl.place_at(p2))
	_check("alice: 2 pumps on the same floor trigger floor pump_efficiency +10%",
		is_equal_approx(_flood._pump_modifiers.evaluate(1.0, FloodSystem.floor_stat_key(&"pump_efficiency", 0)), 1.1)
		and is_equal_approx(_flood.get_compartment_pump_efficiency_multiplier(right_comp.id, right_cell), pump_right_before * 1.1))
	_check("alice: remove 2nd pump turns the bonus back off",
		_ctl.remove_at(p2)
		and is_equal_approx(_flood.get_compartment_pump_efficiency_multiplier(right_comp.id, right_cell), pump_right_before))
	_check("alice: remove 1st pump", _ctl.remove_at(p1))
	_check("alice: remove rack restores all channels", _ctl.remove_at(cell)
		and is_equal_approx(_hazards.repair_seconds_at(cell), repair_before)
		and is_equal_approx(_flood.get_compartment_effective_leak_inflow_rate(comp.id, cell), leak_before)
		and is_equal_approx(_econ.shared_eval(1.0, &"scrap_cost_mult"), cost_eval_before))
	_check("alice: remove partition", _ops.remove_partition(Vector2i(6, 8)))


# —— 7.4 灵乌路空 · 微型太阳核聚变焙炉 ——

func _audit_utsuho(cell: Vector2i) -> void:
	var block := &"utsuho_solar_furnace_2x2"
	var breaker: Vector2i = _breaker_cell()
	var source_card: BlockDefinition = _flood.get_sources()[breaker] as BlockDefinition
	var dawn_before: float = _flood.dawn_drain_ratio()
	var cap0_before: float = _flood.local_stat(Vector2i(6, 8), "power_capacity_bonus", 0.0)
	var cap1_before: float = _flood.local_stat(Vector2i(6, 6), "power_capacity_bonus", 0.0)
	var cap2_before: float = _flood.local_stat(Vector2i(6, 4), "power_capacity_bonus", 0.0)
	var range0_before: float = _flood.local_stat(Vector2i(6, 8), "power_range_x_bonus", 0.0)
	var range1_before: float = _flood.local_stat(Vector2i(6, 6), "power_range_x_bonus", 0.0)
	var range2_before: float = _flood.local_stat(Vector2i(6, 4), "power_range_x_bonus", 0.0)
	var bounds_before: Rect2i = _flood.power_bounds(breaker, source_card)
	var delay_before: float = _flood._power_trip_delay_seconds_at(breaker)
	var taken_before: float = _hazards.shared_eval(1.0, &"hull_damage_taken_mult")
	var quota_before: int = _flood._get_auto_reset_quota()
	_ctl.select_block(block)
	_check("utsuho: solar furnace placed", _ctl.place_at(cell))
	_check("utsuho: ship dawn_drain_ratio x1.25 (0.60 -> 0.75)",
		is_equal_approx(_flood.dawn_drain_ratio(), minf(1.0, dawn_before * 1.25)))
	_check("utsuho: floor_radius 1 expands power_capacity_bonus +1 to deck 0 and adjacent deck 1 only",
		is_equal_approx(_flood.local_stat(Vector2i(6, 8), "power_capacity_bonus", 0.0), cap0_before + 1.0)
		and is_equal_approx(_flood.local_stat(Vector2i(6, 6), "power_capacity_bonus", 0.0), cap1_before + 1.0)
		and is_equal_approx(_flood.local_stat(Vector2i(6, 4), "power_capacity_bonus", 0.0), cap2_before))
	_check("utsuho: floor_radius 1 expands power_range_x_bonus +1 to deck 0 and adjacent deck 1 only",
		is_equal_approx(_flood.local_stat(Vector2i(6, 8), "power_range_x_bonus", 0.0), range0_before + 1.0)
		and is_equal_approx(_flood.local_stat(Vector2i(6, 6), "power_range_x_bonus", 0.0), range1_before + 1.0)
		and is_equal_approx(_flood.local_stat(Vector2i(6, 4), "power_range_x_bonus", 0.0), range2_before))
	var bounds_after: Rect2i = _flood.power_bounds(breaker, source_card)
	_check("utsuho: breaker power_bounds widen by 1 column on both sides",
		bounds_after.position.x == bounds_before.position.x - 1 and bounds_after.end.x == bounds_before.end.x + 1
		and bounds_after.position.y == bounds_before.position.y and bounds_after.end.y == bounds_before.end.y)
	_check("utsuho: floor power_trip_delay_seconds +4s at deck-0 breaker",
		is_equal_approx(_flood._power_trip_delay_seconds_at(breaker), delay_before + 4.0))
	_check("utsuho: ship hull_damage_taken_mult x1.05 (+5% vulnerability)",
		is_equal_approx(_hazards.shared_eval(1.0, &"hull_damage_taken_mult"), taken_before * 1.05))
	_check("utsuho: furnace grants no auto-reset quota", _flood._get_auto_reset_quota() == quota_before)
	if is_equal_approx(taken_before, 1.0):
		_arm_hazard_probe(30)
		var hit: Dictionary = _hazards.modify_hull(-20, &"generic", {})
		_check("utsuho: 20 raw hull damage settles to 21 under +5% taken damage",
			int(hit.get("actual_damage", -1)) == 21 and _hazards.get_hull() == 9)
		_restore_hazard_state()
	_check("utsuho: furnace removed", _ctl.remove_at(cell))
	_check("utsuho: all channels rolled back",
		is_equal_approx(_flood.dawn_drain_ratio(), dawn_before)
		and is_equal_approx(_flood.local_stat(Vector2i(6, 6), "power_capacity_bonus", 0.0), cap1_before)
		and is_equal_approx(_flood.local_stat(Vector2i(6, 6), "power_range_x_bonus", 0.0), range1_before)
		and is_equal_approx(_hazards.shared_eval(1.0, &"hull_damage_taken_mult"), taken_before)
		and is_equal_approx(_flood._power_trip_delay_seconds_at(breaker), delay_before)
		and _flood.power_bounds(breaker, source_card) == bounds_before)


# —— 7.5 帕秋莉 · 七曜避水魔导书阁 ——

func _audit_patchouli(cell: Vector2i) -> void:
	var block := &"patchouli_grimoire_altar_2x2"
	var breaker: Vector2i = _breaker_cell()
	var source_card: BlockDefinition = _flood.get_sources()[breaker] as BlockDefinition
	var comp: FloodSystem.Compartment = _flood.get_compartment_at(cell)
	var base_leak: float = _flood.get_effective_leak_inflow_rate()
	var leak_before: float = _flood.get_compartment_effective_leak_inflow_rate(comp.id, cell)
	var trip_before: float = _flood.get_compartment_effective_power_trip_threshold_pct(comp.id, cell)
	var bounds_before: Rect2i = _flood.power_bounds(breaker, source_card)
	var chance_before: float = _flood.local_stat(breaker, "power_surge_trip_chance", 1.0)
	_ctl.select_block(block)
	_check("patchouli: grimoire altar placed", _ctl.place_at(cell))
	# 专武在船触发帕秋莉觉醒（漏水光环 -10% → -18%、新增分舱跳闸阈值 +10），叠加书阁楼层 -18% / +15：
	# 漏水 2.5 × 0.82（楼层） × 0.82（觉醒光环） = 1.681；阈值 65 + 10 + 15 = 90。
	_check("patchouli: floor leak_inflow_rate -18% stacks with awakened -18% aura (2.5 x 0.82 x 0.82 = 1.681)",
		is_equal_approx(leak_before, base_leak * 0.9)
		and is_equal_approx(_flood.get_compartment_effective_leak_inflow_rate(comp.id, cell), base_leak * 0.82 * 0.82))
	_check("patchouli: floor power_trip_threshold_pct +15 stacks with awakened +10 aura (clamped to 80)",
		is_equal_approx(trip_before, 65.0)
		and is_equal_approx(_flood.get_compartment_effective_power_trip_threshold_pct(comp.id, cell), minf(trip_before + 10.0 + 15.0, FloodSystem.MAX_POWER_TRIP_THRESHOLD_PCT)))
	var bounds_after: Rect2i = _flood.power_bounds(breaker, source_card)
	_check("patchouli: floor power_range_x_bonus +1 widens breaker bounds by 1 each side",
		bounds_after.position.x == bounds_before.position.x - 1 and bounds_after.end.x == bounds_before.end.x + 1)
	var chance_after: float = _flood.local_stat(breaker, "power_surge_trip_chance", 1.0)
	_check("patchouli: ship power_surge_trip_chance -0.2 (%.2f -> %.2f)" % [chance_before, chance_after],
		is_equal_approx(chance_after, chance_before - 0.2) and chance_after > 0.0 and chance_after < 1.0)
	# WeatherSystem 实机浪涌：0.8 概率下高掷必 miss、低掷仍命中。
	var rng: RandomNumberGenerator = _weather.get_weather_rng()
	var saved_state: int = rng.state
	rng.state = _rng_state_for_roll_at_least(chance_after)
	var missed: bool = _weather.trigger_power_surge(1, "any", 0.0)
	_check("patchouli: weather surge at %.2f chance misses on a high roll" % chance_after,
		not missed and _flood.circuit_state(breaker) >= 0.0)
	rng.state = _rng_state_for_roll_below(chance_after)
	var hit: bool = _weather.trigger_power_surge(1, "any", 0.0)
	_check("patchouli: weather surge at %.2f chance still hits on a low roll" % chance_after,
		hit and _flood.circuit_state(breaker) < 0.0)
	rng.state = saved_state
	_reset_power_and_water()
	_check("patchouli: grimoire altar removed", _ctl.remove_at(cell))
	_check("patchouli: all four channels rolled back",
		is_equal_approx(_flood.get_compartment_effective_leak_inflow_rate(comp.id, cell), leak_before)
		and is_equal_approx(_flood.get_compartment_effective_power_trip_threshold_pct(comp.id, cell), trip_before)
		and is_equal_approx(_flood.local_stat(breaker, "power_surge_trip_chance", 1.0), chance_before)
		and _flood.power_bounds(breaker, source_card) == bounds_before)


# —— 7.6 小恶魔 · 魔馆快跑滚轮书车 ——

func _audit_koakuma(cell: Vector2i) -> void:
	var block := &"koakuma_book_trolley_2x1"
	var probe := Vector2i(6, 8)
	var move_before: float = _flood.local_stat(probe, "crew.move_speed", 1.0)
	var repair_before: float = _hazards.repair_seconds_at(cell)
	var reset_before: float = _flood.local_stat(probe, "crew.reset_seconds", 2.4)
	var cost_before: float = _econ.shared_eval(1.0, &"scrap_cost_mult")
	var bonus_before: float = _econ.shared_eval(0.0, &"scrap_daily_bonus")
	var koakuma_state: CrewSystem.CompanionState = _crew.get_companion(&"koakuma")
	var speed_before: float = _crew._compute_move_speed(koakuma_state, probe) if koakuma_state != null else -1.0
	var scrap0: int = _econ.get_scrap()
	_econ._on_night_report(0, true)
	var report_before: int = _econ.get_scrap() - scrap0
	_ctl.select_block(block)
	_check("koakuma: book trolley placed", _ctl.place_at(cell))
	_check("koakuma: floor crew.move_speed +10% (local_stat and crew move speed)",
		is_equal_approx(_flood.local_stat(probe, "crew.move_speed", 1.0), move_before * 1.1)
		and koakuma_state != null and is_equal_approx(_crew._compute_move_speed(koakuma_state, probe), speed_before * 1.1))
	_check("koakuma: floor hazard repair_seconds -15%",
		is_equal_approx(_hazards.repair_seconds_at(cell), repair_before * 0.85))
	_check("koakuma: floor crew.reset_seconds -15%",
		is_equal_approx(_flood.local_stat(probe, "crew.reset_seconds", 2.4), reset_before * 0.85)
		and is_equal_approx(CrewTraits.reset_seconds(null, probe, _flood, 2.4), maxf(reset_before * 0.85, 0.5)))
	_check("koakuma: ship scrap_cost_mult -12% (quote 100 -> 88)",
		is_equal_approx(_econ.shared_eval(1.0, &"scrap_cost_mult"), cost_before * 0.88)
		and _econ.quote_build_cost(100) == roundi(100.0 * cost_before * 0.88))
	_check("koakuma: ship scrap_daily_bonus +6",
		is_equal_approx(_econ.shared_eval(0.0, &"scrap_daily_bonus"), bonus_before + 6.0))
	var scrap1: int = _econ.get_scrap()
	_econ._on_night_report(0, true)
	var report_after: int = _econ.get_scrap() - scrap1
	_check("koakuma: night report pays +6 extra scrap (%d -> %d)" % [report_before, report_after],
		report_before > 0 and report_after - report_before == 6)
	_check("koakuma: book trolley removed", _ctl.remove_at(cell))
	_check("koakuma: all five channels rolled back",
		is_equal_approx(_flood.local_stat(probe, "crew.move_speed", 1.0), move_before)
		and is_equal_approx(_hazards.repair_seconds_at(cell), repair_before)
		and is_equal_approx(_flood.local_stat(probe, "crew.reset_seconds", 2.4), reset_before)
		and is_equal_approx(_econ.shared_eval(1.0, &"scrap_cost_mult"), cost_before)
		and is_equal_approx(_econ.shared_eval(0.0, &"scrap_daily_bonus"), bonus_before))


# —— 7.7 因幡帝 · 强运胡萝卜招福匣 ——

func _audit_tewi(cell: Vector2i) -> void:
	var block := &"tewi_lucky_chest_1x1"
	var gain_before: float = _econ.shared_eval(1.0, &"scrap_gain_mult")
	var evade_before: float = _hazards.get_evade_chance()
	var evade_bonus_before: float = _hazards.shared_eval(0.0, &"hull_damage_evade_scrap_bonus")
	var scrap0: int = _econ.get_scrap()
	_econ.add_scrap(20, ScrapEconomy.REASON_EVENT)
	var gain_probe_before: int = _econ.get_scrap() - scrap0
	_ctl.select_block(block)
	_check("tewi: lucky chest placed", _ctl.place_at(cell))
	var gain_after: float = _econ.shared_eval(1.0, &"scrap_gain_mult")
	_check("tewi: ship scrap_gain_mult +15% (1.0 -> 1.15)",
		is_equal_approx(gain_after, gain_before * 1.15) and is_equal_approx(gain_after, 1.15))
	_check("tewi: ship hull_damage_evade_chance +0.2 (0.0 -> 0.2)",
		is_equal_approx(_hazards.get_evade_chance(), evade_before + 0.2) and is_zero_approx(evade_before))
	_check("tewi: ship hull_damage_evade_scrap_bonus +6",
		is_equal_approx(_hazards.shared_eval(0.0, &"hull_damage_evade_scrap_bonus"), evade_bonus_before + 6.0))
	var scrap1: int = _econ.get_scrap()
	_econ.add_scrap(20, ScrapEconomy.REASON_EVENT)
	_check("tewi: +15%% scrap gain turns 20 into 23 (before: %d)" % gain_probe_before,
		gain_probe_before == 20 and _econ.get_scrap() - scrap1 == roundi(20.0 * gain_after) and _econ.get_scrap() - scrap1 == 23)
	# 实机闪避：20% 概率命中闪避并回收 6 废料（废料再吃 +15% 获取加成 -> 7）。
	_arm_hazard_probe(50)
	_hazards._evade_rng.seed = _find_seed_below(0.2)
	var scrap2: int = _econ.get_scrap()
	var evaded: Dictionary = _hazards.modify_hull(-2, &"generic", {})
	var expected_evade_gain: int = roundi(6.0 * gain_after)
	_check("tewi: 20%% evade dodges the hit and pays 6 scrap (x1.15 = %d)" % expected_evade_gain,
		bool(evaded.get("evaded", false)) and int(evaded.get("actual_damage", -1)) == 0
		and _hazards.get_hull() == 50 and int(evaded.get("scrap_gained", -1)) == expected_evade_gain
		and _econ.get_scrap() - scrap2 == expected_evade_gain)
	_hazards._evade_rng.seed = _find_seed_at_least(0.2)
	var hit: Dictionary = _hazards.modify_hull(-2, &"generic", {})
	_check("tewi: a non-evade roll still takes full 2 damage",
		not bool(hit.get("evaded", true)) and int(hit.get("actual_damage", -1)) == 2 and _hazards.get_hull() == 48)
	_restore_hazard_state()
	_check("tewi: lucky chest removed", _ctl.remove_at(cell))
	_check("tewi: all three channels rolled back",
		is_equal_approx(_econ.shared_eval(1.0, &"scrap_gain_mult"), gain_before)
		and is_zero_approx(_hazards.get_evade_chance())
		and is_zero_approx(_hazards.shared_eval(0.0, &"hull_damage_evade_scrap_bonus")))


# —— 确定性随机探针 ——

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
	for s: int in range(1, 4000):
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		var before: int = probe.state
		if probe.randf_range(0.0, 1.0) >= threshold:
			return before
	return 0


func _rng_state_for_roll_below(threshold: float) -> int:
	for s: int in range(1, 4000):
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		var before: int = probe.state
		if probe.randf_range(0.0, 1.0) < threshold:
			return before
	return 0
