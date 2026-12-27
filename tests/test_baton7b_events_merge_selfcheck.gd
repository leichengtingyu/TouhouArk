extends Node
const Baseline = preload("res://tests/baseline_helper.gd")
## 第 7B 棒专项自检（只读）：125 张 Wave 2 纯新增事件卡与插图合流、登船文案与插图画面对齐、
## 名作展示分类显示名，以及 5 项高危禁覆文件指纹。全程不写盘、不实例化沙盒。

const ART_MANIFEST_PATH: String = "res://data/art_manifest.json"
const TEWI_PATH: String = "res://data/events/milestone/crew_unlock/tewi.json"
const MEILING_PATH: String = "res://data/events/milestone/crew_unlock/meiling.json"

## 展示文案口径用拼接构造，避免本文件自身被文案扫描误判。
const ART_CATEGORY: String = "艺术" + "名作"
const FILM_CATEGORY: String = "影视" + "漫画"
const LEGACY_CATEGORY: String = "古典" + "名作"
const LEGACY_TERM: String = "巨" + "作"
const LEGACY_FILM: String = "电影" + "与电视"
const FORBIDDEN_NEW: String = "美术" + "名作"

## 7B 合入的 125 个纯新增插图键（每键对应唯一一张新卡）。
const NEW_KEYS: Array[String] = [
	"evt_daily_cirnomurasa_iceanchor", "evt_daily_duo_cirno_patchouli_coolant", "evt_daily_duo_flandre_koakuma_books", "evt_daily_duo_marisa_okuu_firepower",
	"evt_daily_duo_nitori_tewi_gacha", "evt_daily_duo_reimu_meiling_tax", "evt_daily_duo_remilia_murasa_admiral", "evt_daily_duo_sanae_alice_gundam",
	"evt_daily_duo_seija_koishi_invisible", "evt_daily_duo_youmu_sakuya_kitchen", "evt_daily_flandre_prism_lamp", "evt_daily_koishi_hat_stowaway",
	"evt_daily_koishiseija_upsidedown_tea", "evt_daily_koishiseija_upsidedown_tea_b", "evt_daily_marisanitori_overclock", "evt_daily_orin_cat_cart_haul",
	"evt_daily_reimuseija_prank", "evt_daily_remiflan_pillow_fort", "evt_daily_remilia_koishi_raft", "evt_daily_sanaereimu_amulet_war",
	"evt_daily_satori_flandre_chest", "evt_daily_satori_koishi_deck", "evt_daily_satoriorin_ledger", "evt_daily_solo_alice_night_mending",
	"evt_daily_solo_cirno_arithmetic", "evt_daily_solo_flandre_prism_lamp", "evt_daily_solo_koakuma_inventory", "evt_daily_solo_koishi_fishing",
	"evt_daily_solo_marisa_goodapple", "evt_daily_solo_marisa_goodapple_b", "evt_daily_solo_marisa_rare_event", "evt_daily_solo_meiling_gate_nap",
	"evt_daily_solo_okuu_sun_drying", "evt_daily_solo_patchouli_damp_tea", "evt_daily_solo_sakuya_rust_knives", "evt_daily_solo_tewi_lucky_haul",
	"evt_daily_youreisen_drill", "evt_duo_alice_nitori_puppetpump", "evt_duo_flandre_meiling_taichi", "evt_duo_koishi_tewi_nettrap",
	"evt_duo_marisa_alice_plank", "evt_duo_marisa_patchouli_rappel", "evt_duo_meiling_murasa_anchor", "evt_duo_meiling_sakuya_watch",
	"evt_duo_murasa_orin_salvage", "evt_duo_murasa_reisen_hammock", "evt_duo_murasa_seija_keel", "evt_duo_nitori_cirno_steam",
	"evt_duo_nitori_reisen_blackmarket", "evt_duo_nitori_youmu_whetstone", "evt_duo_okuu_cirno_sauna", "evt_duo_okuu_orin_boiler",
	"evt_duo_orin_cirno_skates", "evt_duo_orin_sanae_mascot", "evt_duo_patchouli_koakuma_mold", "evt_duo_reimu_koakuma_deficit",
	"evt_duo_reimu_sanae_donation", "evt_duo_reisen_cirno_iceblock", "evt_duo_remilia_koishi_teacake", "evt_duo_remilia_koishi_teacake_b",
	"evt_duo_remilia_sakuya_tilt", "evt_duo_sanae_cirno_hailstorm", "evt_duo_satori_flandre_blocks", "evt_duo_satori_flandre_blocks_b",
	"evt_duo_satori_okuu_scold", "evt_duo_seija_nitori_reversepipe", "evt_duo_seija_orin_corridor", "evt_duo_tewi_reisen_pitfall",
	"evt_duo_youmu_murasa_waterline", "evt_duo_youmu_orin_sashimi", "evt_duo_youmu_sanae_wavesplit", "evt_enc_duo_cirno_okuu_steamraft",
	"evt_enc_duo_koakuma_orin_catboat", "evt_enc_duo_marisa_nitori_sub", "evt_enc_duo_patchouli_alice_library", "evt_enc_duo_reimu_sanae_raft",
	"evt_enc_duo_reisen_tewi_escapepod", "evt_enc_duo_sakuya_meiling_gate", "evt_enc_duo_tewi_murasa_scam", "evt_enc_duo_youmu_seija_upsidedown",
	"evt_group_inverted_ball", "evt_group_komeiji_sunset_tea", "evt_group_komeiji_sunset_tea_b", "evt_group_leak_rescue",
	"evt_group_manman_drift", "evt_group_mist_wrong_boat", "evt_group_raise_sail", "evt_group_scarlet_nightpatrol",
	"evt_group_scarlet_nightpatrol_b", "evt_salvage_ad_filter_upgrade", "evt_salvage_ad_gacha_pump_raft", "evt_salvage_ad_lv99_raft",
	"evt_salvage_baka_iceberg_drift", "evt_salvage_eientei_herb_buoy", "evt_salvage_hakugyokurou_wreck", "evt_salvage_kappa_scrap_barge",
	"evt_salvage_library_waterproof_case", "evt_salvage_myouren_bronze_bell", "evt_salvage_scarlet_wine_cask", "evt_salvage_yukari_gap_parcel",
	"evt_special_quartet_sunset_tea", "evt_trio_abyss_hull_crisis", "evt_trio_arcane_doll_repair", "evt_trio_blade_thread_precision",
	"evt_trio_chireiden_grill", "evt_trio_disaster_weather_trio", "evt_trio_inverted_heist_trio", "evt_trio_leak_tripartite",
	"evt_trio_mountain_shrine_biz", "evt_trio_nuclear_steam_ark", "evt_trio_phantom_engine_crew", "evt_trio_prank_chaos_trio",
	"evt_trio_scarlet_ice_chaos", "evt_trio_scarlet_library_chase", "evt_trio_scarlet_origin_party", "evt_trio_sdm_duty_roster",
	"evt_trio_sdm_longtable", "evt_trio_slacker_awning", "evt_trio_underworld_boat_club", "evt_trio_water_spirits_array",
	"evt_weather_blizzard_ice_bridge", "evt_weather_calm_mirror_sea", "evt_weather_scarlet_mist_mirage", "evt_weather_thunder_copper_eels",
	"evt_weather_typhoon_chime_eye"
]

## 6 组 50/50 互斥差分对基名（另有 `_b` 变体）。
const PAIR_BASES: Array[String] = [
	"daily_pair_koishiseija_upsidedown_tea",
	"daily_pair_remiliakoishi_teacake",
	"daily_pair_satoriflandre_blocks",
	"daily_group_scarlet_nightpatrol",
	"daily_group_komeiji_sunset_tea",
	"daily_solo_marisa_goodapple",
]

## 车万梗极稀有卡：4 组共 5 张（`daily_solo_marisa_goodapple` 另有 `_b` 变体）。
const RARE_CARDS: Array[String] = [
	"daily_group_manman_drift",
	"daily_solo_cirno_arithmetic",
	"daily_solo_marisa_goodapple",
	"daily_solo_marisa_goodapple_b",
	"daily_solo_marisa_rare_event",
]

## 5 项高危文件 SHA-256（与 7A 的 9D 玉价更新一致）。
const PROTECTED_SHA: Dictionary = {
	"res://assets/sprites/events/evt_crew_reimu_arrival.png": "8551e5bc9c81f4648f0103439903cf334945fdc4ac782722adb5918d949aaaa0",
	"res://assets/sprites/events/special/evt_daily_satori_deck.png": "6c64c505800c8cd3be11ed0a411aab19e2571c89d4d0d1309c7d2de47e6fb75f",
	"res://assets/sprites/events/special/evt_touhou_remilia_water.png": "d0960a974cb0fd2a9e352e262a8ab131cd76c73eea15dd5cf9f9640dde32dbf0",
	"res://data/blocks/signature/cirno_fumo_icemaker_2x4.json": "d5010935bb637588ce25282f37f128500ab140f73704c0c6e120919fc6e34803",
	"res://data/blocks/signature/marisa_broom_rack_1x2.json": "7ac58b3ad7b726ae10fd5918606bba523b07519ef55100d1a52774b8e0ad91d0",
}

var _registry: EventCardRegistry = null
var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_registry = EventCardRegistry.new()
	_cards_and_art()
	_pairs_and_rare()
	_arrival_copy()
	_artwork_labels()
	_protected_files()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(int(_failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)


# —— 1. 全量事件卡 / 125 张新卡与新图 ——


func _cards_and_art() -> void:
	var loaded: bool = _registry.load_from_file()
	var cards: Array = _registry.get_all_cards()
	# 25d 授权同步：合入 25a/25c 后 218 包 / 319 卡 / 301 插图，允许 25a 新海况打捞图 1344×756。
	_check(loaded and _registry.get_loaded_files().size() == Baseline.count("events_files") and _registry.get_card_count() == Baseline.count("events_cards")
		and _registry.get_last_load_errors().is_empty() and cards.size() == Baseline.count("events_cards"),
		"全量事件卡：218 个主题包 / 319 张卡加载 0 报错")
	var ids: Dictionary = {}
	var key_use: Dictionary = {}
	for card: Dictionary in cards:
		var card_id: String = str(card.get("id", ""))
		ids[card_id] = int(ids.get(card_id, 0)) + 1
		var key: String = str(card.get("illustration_key", ""))
		key_use[key] = int(key_use.get(key, 0)) + 1
	var duplicate_ids: Array[String] = []
	for card_id in ids.keys():
		if str(card_id).is_empty() or int(ids[card_id]) != 1:
			duplicate_ids.append(str(card_id))
	_check(ids.size() == Baseline.count("events_cards") and duplicate_ids.is_empty(),
		"319 张事件卡 0 重复 ID、0 空 ID " + str(duplicate_ids.slice(0, 5)))

	var modal: EventModal = EventModal.new()
	var index: Dictionary = modal.rebuild_illustration_index()
	_check(index.size() == Baseline.count("manifest_event_illustrations") and modal.get_illustration_duplicates().is_empty(),
		"事件插图索引：301 个键、0 重名告警")
	var manifest: Dictionary = ConfigLoader.load_dict(ART_MANIFEST_PATH)
	var declared: Dictionary = ConfigLoader.get_dict(manifest, "event_illustrations")
	_check(declared.size() == Baseline.count("manifest_event_illustrations") and declared.size() == index.size(),
		"art_manifest 事件插图段 301 键且与索引等量")

	var broken: Array[String] = []
	for card: Dictionary in cards:
		var key: String = str(card.get("illustration_key", ""))
		var path: String = str(index.get(key, ""))
		if key.is_empty() or path.is_empty() or str(declared.get(key, "")) != path \
				or not ResourceLoader.exists(path, "Texture2D"):
			broken.append(str(card.get("id", "")))
			continue
		var texture: Texture2D = ResourceLoader.load(path) as Texture2D
		if texture == null or (texture.get_size() != Vector2(800, 450) and texture.get_size() != Vector2(1344, 756)):
			broken.append(str(card.get("id", "")))
	_check(broken.is_empty(), "319 张卡插图 0 断链、全部解析为 800×450 或 1344×756 " + str(broken.slice(0, 5)))
	var variant_broken: Array[String] = []
	for vcard: Dictionary in cards:
		for vk_var: Variant in (vcard.get("illustration_variants", []) as Array):
			var vk: String = str(vk_var)
			var vpath: String = str(index.get(vk, ""))
			if vpath == "" or str(declared.get(vk, "")) != vpath or not ResourceLoader.exists(vpath, "Texture2D"):
				variant_broken.append(vk)
				continue
			var vtex: Texture2D = ResourceLoader.load(vpath) as Texture2D
			if vtex == null or vtex.get_size() != Vector2(800, 450):
				variant_broken.append(vk)
	_check(variant_broken.is_empty(), "全部 illustration_variants 插图声明一致且精确 800×450")

	var problems: Array[String] = []
	for key: String in NEW_KEYS:
		var expected: String = "res://assets/sprites/events/%s.png" % key
		if int(key_use.get(key, 0)) != 1:
			problems.append("占用 " + key)
		if str(declared.get(key, "")) != expected or str(index.get(key, "")) != expected:
			problems.append("登记 " + key)
		if not ResourceLoader.exists(expected, "Texture2D"):
			problems.append("缺图 " + key)
			continue
		var texture: Texture2D = ResourceLoader.load(expected) as Texture2D
		if texture == null or (texture.get_size() != Vector2(800, 450) and texture.get_size() != Vector2(1344, 756)):
			problems.append("尺寸 " + key)
	_check(NEW_KEYS.size() == 125, "7B 白名单固定为 125 个新插图键")
	_check(problems.is_empty(), "125 张新卡与 125 张新图一一对应且可解析 " + str(problems.slice(0, 5)))
	modal.free()


# —— 2. 6 组互斥差分对 + 车万梗极稀有卡 ——


func _pairs_and_rare() -> void:
	var pair_ok: bool = true
	for base: String in PAIR_BASES:
		var first: Dictionary = _registry.get_card(StringName(base))
		var second: Dictionary = _registry.get_card(StringName(base + "_b"))
		var flags: Array[String] = _seen_flags(first)
		var usable: bool = not first.is_empty() and not second.is_empty() and flags.size() == 1 \
			and flags[0].ends_with("_seen") and _seen_flags(second) == flags \
			and _every_option_sets(first, flags[0]) and _every_option_sets(second, flags[0]) \
			and _gates_on_flag(first, flags[0]) and _gates_on_flag(second, flags[0]) \
			and int(first.get("weight", 0)) == int(second.get("weight", -1)) \
			and str(first.get("pool", "")) == str(second.get("pool", "")) \
			and int(first.get("priority", -1)) == int(second.get("priority", -2)) \
			and int(first.get("cooldown_days", -1)) == int(second.get("cooldown_days", -2))
		if not usable:
			pair_ok = false
			printerr("互斥差分对配置异常: ", base)
	_check(pair_ok, "6 组 50/50 互斥差分对成对入库、共用 *_seen 旗标且权重/优先级/冷却一致")

	var rare_ok: bool = true
	for card_id: String in RARE_CARDS:
		var card: Dictionary = _registry.get_card(StringName(card_id))
		if card.is_empty() or int(card.get("weight", 0)) != 2 or _min_day(card) < 3:
			rare_ok = false
			printerr("极稀有卡门控异常: ", card_id)
	var weight_two_gated: bool = true
	for card: Dictionary in _registry.get_all_cards():
		if int(card.get("weight", 0)) == 2 and _min_day(card) < 3:
			weight_two_gated = false
			printerr("weight == 2 缺少 min_day >= 3: ", str(card.get("id", "")))
	_check(RARE_CARDS.size() == 5 and rare_ok and weight_two_gated,
		"4 组车万梗极稀有卡（5 张，含 _b 变体）保持 weight == 2 且 min_day >= 3")


func _seen_flags(card: Dictionary) -> Array[String]:
	var flags: Array[String] = []
	for option: Dictionary in card.get("options", []) as Array:
		for effect: Dictionary in option.get("effects", []) as Array:
			if str(effect.get("type", "")) != "set_flag":
				continue
			var flag: String = str((effect.get("params", {}) as Dictionary).get("flag", ""))
			if not flags.has(flag):
				flags.append(flag)
	return flags


func _every_option_sets(card: Dictionary, flag: String) -> bool:
	var options: Array = card.get("options", []) as Array
	if options.is_empty():
		return false
	for option: Dictionary in options:
		var hit: bool = false
		for effect: Dictionary in option.get("effects", []) as Array:
			if str(effect.get("type", "")) == "set_flag" \
					and str((effect.get("params", {}) as Dictionary).get("flag", "")) == flag:
				hit = true
		if not hit:
			return false
	return true


func _gates_on_flag(card: Dictionary, flag: String) -> bool:
	for condition: Dictionary in card.get("conditions", []) as Array:
		if str(condition.get("type", "")) == "flag_not_set" \
				and str((condition.get("params", {}) as Dictionary).get("flag", "")) == flag:
			return true
	return false


func _min_day(card: Dictionary) -> int:
	var value: int = -1
	for condition: Dictionary in card.get("conditions", []) as Array:
		if str(condition.get("type", "")) == "min_day":
			value = maxi(value, int((condition.get("params", {}) as Dictionary).get("day", 0)))
	return value


# —— 3. 登船文案与插图画面对齐 ——


func _arrival_copy() -> void:
	var tewi_raw: String = FileAccess.get_file_as_string(TEWI_PATH)
	var meiling_raw: String = FileAccess.get_file_as_string(MEILING_PATH)
	_check(tewi_raw.contains("鲨鱼") and tewi_raw.contains("因幡帝"),
		"因幡帝登船文案含「踩鲨鱼踏浪」关键画面")
	_check(meiling_raw.contains("木桥") and meiling_raw.contains("气"),
		"红美铃登船文案含「运起气扶住木桥」关键画面")
	var tewi: Dictionary = _registry.get_card(&"milestone_recruit_tewi")
	var meiling: Dictionary = _registry.get_card(&"milestone_recruit_meiling")
	_check(_recruit_intact(tewi, "tewi", 10) and str(tewi.get("illustration_key", "")) == "evt_crew_tewi_arrival",
		"因幡帝卡 id/pool/插图键与招募条件效果完好")
	_check(_recruit_intact(meiling, "meiling", 9) and str(meiling.get("illustration_key", "")) == "evt_crew_meiling_arrival",
		"红美铃卡 id/pool/插图键与招募条件效果完好")


func _recruit_intact(card: Dictionary, crew_id: String, scrap_cost: int) -> bool:
	if card.is_empty() or str(card.get("pool", "")) != "milestone" \
			or str(card.get("id", "")) != "milestone_recruit_" + crew_id:
		return false
	var option: Dictionary = {}
	for candidate: Dictionary in card.get("options", []) as Array:
		if str(candidate.get("id", "")) == "recruit_" + crew_id:
			option = candidate
	if option.is_empty():
		return false
	var gates: Dictionary = {}
	for condition: Dictionary in option.get("conditions", []) as Array:
		gates[str(condition.get("type", ""))] = condition.get("params", {})
	var jade: int = int((gates.get("min_spirit_jade", {}) as Dictionary).get("amount", 0))
	var scrap: int = int((gates.get("min_scrap", {}) as Dictionary).get("amount", 0))
	if not gates.has("has_free_crew_slot") or jade != 1 or scrap != scrap_cost:
		return false
	var recruited: bool = false
	var jade_delta: int = 0
	var scrap_delta: int = 0
	for effect: Dictionary in option.get("effects", []) as Array:
		var params: Dictionary = effect.get("params", {}) as Dictionary
		match str(effect.get("type", "")):
			"recruit_crew":
				recruited = str(params.get("card_id", "")) == crew_id
			"add_spirit_jade":
				jade_delta = int(params.get("amount", 0))
			"add_scrap":
				scrap_delta = int(params.get("amount", 0))
	return recruited and jade_delta == -1 and scrap_delta == -scrap_cost


# —— 4. 名作展示文案与存档协议 ——


func _artwork_labels() -> void:
	var labels: Dictionary = ArtworkDetailView.CATEGORY_LABELS
	_check(str(labels.get("classical_art", "")) == ART_CATEGORY
		and str(labels.get("film_tv", "")) == FILM_CATEGORY
		and str(labels.get("video_game", "")) == "电子游戏",
		"三分类显示名为 " + ART_CATEGORY + " / " + FILM_CATEGORY + " / 电子游戏")
	_check(ArtworkCardRegistry.CATEGORY_CLASSICAL == "classical_art"
		and ArtworkCardRegistry.ALLOWED_CATEGORIES.has("classical_art")
		and ArtworkCardRegistry.CATEGORY_FILM_TV == "film_tv"
		and ArtworkCardRegistry.CATEGORY_VIDEO_GAME == "video_game",
		"classical_art / film_tv / video_game 内部键零改动")
	var system := ArtworkSystem.new()
	var snapshot: Dictionary = system.export_state()
	_check(snapshot.has("owned_ids") and snapshot.has("mounts") and snapshot.has("miss_streak")
		and snapshot.has("salvage_serial") and int(snapshot.get("version", 0)) == ArtworkSystem.STATE_VERSION,
		"ArtworkSystem 旧存档字段 owned_ids/mounts 等保持兼容")
	_check(ArtGalleryStore.DEFAULT_PATH == "user://art_gallery.json",
		"永久图鉴仍写 user://art_gallery.json")
	var sandbox: String = FileAccess.get_file_as_string("res://scenes/m2_sandbox.gd")
	_check(sandbox.contains("\"artworks\": _artworks.export_state()")
		and sandbox.contains("data.get(\"artworks\""),
		"正式存档顶层 artworks 字段读写保持兼容")
	var offenders: Array[String] = _scan_copy()
	_check(offenders.is_empty(),
		"scenes/core/data/tests 文案零旧分类名、零禁用新名，旧词仅作分类新名出现 " + str(offenders.slice(0, 6)))


func _scan_copy() -> Array[String]:
	var offenders: Array[String] = []
	for root: String in ["res://scenes", "res://core", "res://data", "res://tests"]:
		_scan_dir(root, offenders)
	return offenders


func _scan_dir(dir_path: String, offenders: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_scan_dir(full, offenders)
			elif [".gd", ".json", ".tscn"].has(entry.get_extension().to_lower()):
				var text: String = FileAccess.get_file_as_string(full)
				if text.contains(LEGACY_CATEGORY) or text.contains(FORBIDDEN_NEW) \
						or text.contains(LEGACY_TERM) or text.contains(LEGACY_FILM):
					offenders.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


# —— 5. 5 项高危禁覆文件 ——


func _protected_files() -> void:
	var all_ok: bool = true
	for path: String in PROTECTED_SHA:
		if FileAccess.get_sha256(path) != str(PROTECTED_SHA[path]):
			all_ok = false
			printerr("高危禁覆文件指纹变化: ", path)
	_check(PROTECTED_SHA.size() == 5 and all_ok, "5 项高危禁覆文件 SHA-256 完好无损")
