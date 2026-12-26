extends Node2D
## 第 26c 棒专项自检：8 类浮世绘灾难 / 海况 VFX 视觉升级（纯数据驱动分层渲染 × 动态演出 × F1 预览）。

const SaveManager = preload("res://core/save_manager.gd")
const WeatherVfxLayer = preload("res://scenes/weather_vfx_layer.gd")
const M2_SCENE_PATH := "res://scenes/m2_sandbox.tscn"
const VFX_CONFIG_PATH := "res://data/weather_vfx.json"
const WEATHER_CARDS_PATH := "res://data/weather_cards.json"

const VFX_PNGS: Array[String] = [
	"res://assets/sprites/vfx/weather/vfx_cold_snap_frost_icicles.png",
	"res://assets/sprites/vfx/weather/vfx_driftwood_algae_tangle.png",
	"res://assets/sprites/vfx/weather/vfx_fog_cloud_bank.png",
	"res://assets/sprites/vfx/weather/vfx_ghost_tide_foxfire.png",
	"res://assets/sprites/vfx/weather/vfx_lightning_bolt_strike.png",
	"res://assets/sprites/vfx/weather/vfx_reef_jagged_rocks.png",
	"res://assets/sprites/vfx/weather/vfx_wave_crest_breaker.png",
	"res://assets/sprites/vfx/weather/vfx_whirlpool_vortex.png",
]

const FONT_SHA: Dictionary = {
	"assets/fonts/touhouark_kai_medium.ttf": "eee1dda7d1a8a2c947943c5615fbb94d6ec0756cc169a3806d11039795b46f59",
	"assets/fonts/touhouark_serif_bold.otf": "feec784387176b690e6a80d164326b55a040c3cb6b613eeb730254e348f739b3",
	"assets/fonts/touhouark_serif_regular.otf": "da24f5353b86200c68a3a2364f08345019aca31d1505496f0b84c07a80021cd8",
	"assets/fonts/touhouark_serif_semibold.otf": "1b8a7751dc95869cd1abc1e5f9ddac3e01b833a591b4c6e049be75ba0752666c",
}

const FROZEN_SHA: Dictionary = {
	"core/flood_system.gd": "84c58bbd45739798ce8caa44fec7f97d5b008cff0c378aeedc528d143e3dde65",
	"core/crew_traits.gd": "4a0b3884a6a38a2557e70b4db25cda2888ccb769c18e18531d053422e064b7a9",
	"entities/hazards/hazard_manager.gd": "e3dfb313746afa5e313e13eec0e1af926b9b67d2c18f839e99ace81d23906c00",
	"core/scrap_economy.gd": "3a7589ca318331ad90ee539a886975e065ef0017ead3aed8c1b166f5d7b99fd8",
	"core/art_gallery_store.gd": "9d24aa552ed0d88bad870d46b1aafe1a8a81fe30877573c5c1f04df7552b5815",
	"core/artwork_modifier_bridge.gd": "9cb8696d85988a163b23353a2aef587dd7dc5651feec1e82e1809916783fe3c2",
	"core/artwork_spatial_rules.gd": "bd389f8aac36871b093292baa56de955855d65852a808f23f6563ed78033811b",
	"data/artworks/artwork_cards.json": "69eb2802f0f816151e6e7339788a0c8a4563addfd7fc366af32eaf8919300477",
	"data/artworks/artwork_spatial_rules.json": "b660109e48821b8d3d65ec5d51b7b640edd776040876af0a22848bf1e08ccc0b",
	"data/events/salvage/touhou_satori.json": "94eb647d5455e24e44e99a3048d51730ea281878344a864c0e5e7690bb45d310",
}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await get_tree().process_frame
	_test_frozen_manifest_and_schema()
	_test_assets_and_config_bindings()
	_test_replaced_png_alpha_integrity()
	_test_locked_and_refined_profiles()
	_test_zero_hardcoded_weather_ids()
	await _test_live_layer_preview_and_night_transition()
	print("[baton26c] RESULT: passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[baton26c][FAIL] " + msg)


func _test_frozen_manifest_and_schema() -> void:
	for rel: String in FROZEN_SHA.keys():
		var p: String = "res://" + rel
		_check(FileAccess.file_exists(p) and FileAccess.get_sha256(p) == str(FROZEN_SHA[rel]), "frozen SHA256 unchanged: " + rel)
	for rel: String in FONT_SHA.keys():
		var p: String = "res://" + rel
		_check(FileAccess.file_exists(p) and FileAccess.get_sha256(p) == str(FONT_SHA[rel]), "font SHA256 unchanged: " + rel)
	var manifest: Dictionary = ConfigLoader.load_dict("res://data/art_manifest.json")
	_check((manifest.get("sprites", {}) as Dictionary).size() == 163, "art_manifest sprites remains 163")
	_check((manifest.get("event_illustrations", {}) as Dictionary).size() == 301, "art_manifest event_illustrations remains 301")
	_check(SaveManager.SCHEMA_VERSION == 1, "SaveManager.SCHEMA_VERSION == 1")


func _test_assets_and_config_bindings() -> void:
	for path: String in VFX_PNGS:
		_check(FileAccess.file_exists(path), "png exists: " + path)
		_check(FileAccess.file_exists(path + ".import"), ".import exists: " + path)
		var tex: Texture2D = ResourceLoader.load(path) as Texture2D
		_check(tex != null and tex.get_width() > 0 and tex.get_height() > 0, "Texture2D loads: " + path)

	var cfg: Dictionary = ConfigLoader.load_dict(VFX_CONFIG_PATH)
	_check(not cfg.is_empty(), "weather_vfx.json loaded")
	var profiles: Array = cfg.get("profiles", []) as Array
	_check(profiles.size() == 8, "exact 8 VFX profiles declared, got=%d" % profiles.size())
	var profile_ids: Dictionary = {}
	for item_var: Variant in profiles:
		var p: Dictionary = item_var as Dictionary
		var pid: String = str(p.get("id", ""))
		var tpath: String = str(p.get("texture_path", ""))
		_check(not pid.is_empty() and not profile_ids.has(pid), "unique profile id: " + pid)
		profile_ids[pid] = 0
		_check(ResourceLoader.exists(tpath, "Texture2D"), "profile texture resolves: " + tpath)
		_check(str(p.get("layer_slot", "")) in ["sky_back", "sea_mid", "sea_surface", "screen_fore"], "valid layer_slot for " + pid)
		_check(not str(p.get("name", "")).is_empty(), "non-empty display name for " + pid)

	var weather_cfg: Dictionary = ConfigLoader.load_dict(WEATHER_CARDS_PATH)
	var real_weather_ids: Dictionary = {}
	for card_var: Variant in weather_cfg.get("cards", []) as Array:
		real_weather_ids[str((card_var as Dictionary).get("id", ""))] = true

	var bindings: Dictionary = cfg.get("weather_bindings", {}) as Dictionary
	_check(bindings.size() == real_weather_ids.size(), "weather_bindings covers all weather cards")
	for wid_var: Variant in bindings.keys():
		var wid: String = str(wid_var)
		_check(real_weather_ids.has(wid), "binding weather_id exists in weather_cards.json: " + wid)
		for pid_var: Variant in bindings[wid_var] as Array:
			var pid: String = str(pid_var)
			_check(profile_ids.has(pid), "binding references valid profile: %s -> %s" % [wid, pid])
			profile_ids[pid] = int(profile_ids[pid]) + 1

	for pid: String in profile_ids.keys():
		_check(int(profile_ids[pid]) >= 1, "no orphan VFX profile (bound >= 1): " + pid)


func _test_replaced_png_alpha_integrity() -> void:
	# 校验 26c-3 替换后的巨浪浪墙与浅漏斗漩涡贴图具备真实透明通道（非白底）。
	var whirl_tex: Texture2D = ResourceLoader.load("res://assets/sprites/vfx/weather/vfx_whirlpool_vortex.png") as Texture2D
	_check(whirl_tex != null, "whirlpool texture loaded")
	if whirl_tex != null:
		var img: Image = whirl_tex.get_image()
		var w: int = img.get_width()
		var h: int = img.get_height()
		_check(w == 1024 and h > 250 and h < 420, "whirlpool normalized size ~1024x318, got=%dx%d" % [w, h])
		var corners: Array[Color] = [
			img.get_pixel(0, 0),
			img.get_pixel(w - 1, 0),
			img.get_pixel(0, h - 1),
			img.get_pixel(w - 1, h - 1),
		]
		for ci: int in range(corners.size()):
			_check(corners[ci].a < 0.05, "whirlpool corner %d transparent (a=%.3f)" % [ci, corners[ci].a])
		var trans_count: int = 0
		var sample_total: int = 0
		for sy: int in range(0, h, 8):
			for sx: int in range(0, w, 8):
				sample_total += 1
				if img.get_pixel(sx, sy).a < 0.05:
					trans_count += 1
		_check(float(trans_count) / maxf(float(sample_total), 1.0) > 0.25, "whirlpool has real alpha cutout (>25% transparent)")

	var wave_tex: Texture2D = ResourceLoader.load("res://assets/sprites/vfx/weather/vfx_wave_crest_breaker.png") as Texture2D
	_check(wave_tex != null, "wave wall texture loaded")
	if wave_tex != null:
		var img2: Image = wave_tex.get_image()
		var w2: int = img2.get_width()
		var h2: int = img2.get_height()
		_check(w2 == 1024 and h2 > 420 and h2 < 650, "wave wall normalized size ~1024x519, got=%dx%d" % [w2, h2])
		var tl: Color = img2.get_pixel(0, 0)
		var tr: Color = img2.get_pixel(w2 - 1, 0)
		var bl: Color = img2.get_pixel(0, h2 - 1)
		var br: Color = img2.get_pixel(w2 - 1, h2 - 1)
		_check(tl.a < 0.05 and tr.a < 0.05, "wave wall top corners transparent (a=%.3f, %.3f)" % [tl.a, tr.a])
		_check(bl.r < 0.25 and bl.g < 0.30 and bl.b < 0.35 and br.r < 0.25 and br.g < 0.30 and br.b < 0.35,
			"wave wall bottom sea base is dark indigo (not white background)")
		var trans_count2: int = 0
		var sample_total2: int = 0
		for sy2: int in range(0, h2, 8):
			for sx2: int in range(0, w2, 8):
				sample_total2 += 1
				if img2.get_pixel(sx2, sy2).a < 0.05:
					trans_count2 += 1
		_check(float(trans_count2) / maxf(float(sample_total2), 1.0) > 0.25, "wave wall has real alpha sky cutout (>25% transparent)")


func _test_locked_and_refined_profiles() -> void:
	var cfg: Dictionary = ConfigLoader.load_dict(VFX_CONFIG_PATH)
	var by_id: Dictionary = {}
	for item_var: Variant in cfg.get("profiles", []) as Array:
		var p: Dictionary = item_var as Dictionary
		by_id[str(p.get("id", ""))] = p

	# 1. 严格校验 4 项已达标 VFX 零改动
	var locked_spec: Dictionary = {
		"lightning_bolt_strike": {"slot": "sky_back", "mode": "surge_flash", "op": 0.88, "blend": "add", "tint": "#fff5c8", "scale": 1.18, "count": 2},
		"fog_cloud_bank": {"slot": "sky_back", "mode": "tiled_scroll", "op": 0.52, "blend": "mix", "tint": "#d5e4e8", "scale": 1.48, "count": 4},
		"ghost_tide_foxfire": {"slot": "screen_fore", "mode": "ambient_particles", "op": 0.42, "blend": "add", "tint": "#9efce8", "scale": 0.24, "count": 5},
		"frost_icicles": {"slot": "screen_fore", "mode": "static_edge_frost", "op": 0.58, "blend": "mix", "tint": "#dcf2ff", "scale": 0.92, "count": 6},
	}
	for pid: String in locked_spec.keys():
		var spec: Dictionary = locked_spec[pid] as Dictionary
		var p: Dictionary = by_id.get(pid, {}) as Dictionary
		var m: Dictionary = p.get("motion", {}) as Dictionary
		_check(str(p.get("layer_slot", "")) == str(spec["slot"]), "locked profile layer_slot unchanged: " + pid)
		_check(str(p.get("render_mode", "")) == str(spec["mode"]), "locked profile render_mode unchanged: " + pid)
		_check(is_equal_approx(float(p.get("opacity_night", -1.0)), float(spec["op"])), "locked profile opacity_night unchanged: " + pid)
		_check(str(p.get("blend_mode", "")) == str(spec["blend"]), "locked profile blend_mode unchanged: " + pid)
		_check(str(p.get("tint", "")) == str(spec["tint"]), "locked profile tint unchanged: " + pid)
		_check(is_equal_approx(float(m.get("scale", -1.0)), float(spec["scale"])), "locked profile scale unchanged: " + pid)
		_check(int(m.get("instance_count", -1)) == int(spec["count"]), "locked profile instance_count unchanged: " + pid)
		_check(float(p.get("edge_fade_x", 0.0)) == 0.0 and float(p.get("bottom_fade_y", 0.0)) == 0.0, "locked profile keeps edge/bottom fade disabled: " + pid)

	# 2. 校验 4 项精修 VFX 全部退回 sea_mid 且参数符合 26c-3 规范
	var refined_ids: Array[String] = ["wave_crest_breaker", "whirlpool_vortex", "reef_jagged_rocks", "driftwood_algae_tangle"]
	for rpid: String in refined_ids:
		var rp: Dictionary = by_id.get(rpid, {}) as Dictionary
		_check(str(rp.get("layer_slot", "")) == "sea_mid", "refined profile placed in sea_mid: " + rpid)
		var has_fade: bool = float(rp.get("edge_fade_x", 0.0)) > 0.0 or float(rp.get("bottom_fade_y", 0.0)) > 0.0
		_check(has_fade, "refined profile enables edge/bottom feather shader: " + rpid)

	var whirl: Dictionary = by_id.get("whirlpool_vortex", {}) as Dictionary
	var whirl_m: Dictionary = whirl.get("motion", {}) as Dictionary
	_check(str(whirl.get("render_mode", "")) == "sea_suction_sway", "whirlpool uses sea_suction_sway mode")
	_check(not whirl_m.has("perspective_squash_y") and not whirl_m.has("spin_speed"), "whirlpool dropped 2.5D spinning disc params")

	var reef_m: Dictionary = (by_id.get("reef_jagged_rocks", {}) as Dictionary).get("motion", {}) as Dictionary
	var drift_m: Dictionary = (by_id.get("driftwood_algae_tangle", {}) as Dictionary).get("motion", {}) as Dictionary
	_check(int(reef_m.get("instance_count", 0)) == 2, "reef_jagged_rocks reduced to 2 asymmetric rocks")
	_check(int(drift_m.get("instance_count", 0)) == 2, "driftwood_algae_tangle reduced to 2 asymmetric tangles")

	# 校验涡流海况不再强行捆绑巨浪
	var bindings: Dictionary = cfg.get("weather_bindings", {}) as Dictionary
	var found_whirl_binding: bool = false
	for wk: Variant in bindings.keys():
		var arr: Array = bindings[wk] as Array
		if arr.has("whirlpool_vortex"):
			found_whirl_binding = true
			_check(arr.size() == 1 and not arr.has("wave_crest_breaker"), "whirlpool weather binding decoupled from wave_crest_breaker")
	_check(found_whirl_binding, "whirlpool_vortex has dedicated weather binding")


func _test_zero_hardcoded_weather_ids() -> void:
	var weather_cfg: Dictionary = ConfigLoader.load_dict(WEATHER_CARDS_PATH)
	var weather_ids: Array[String] = []
	for card_var: Variant in weather_cfg.get("cards", []) as Array:
		weather_ids.append(str((card_var as Dictionary).get("id", "")))
	var scripts: Array[String] = [
		"res://scenes/weather_vfx_layer.gd",
		"res://scenes/debug_panel.gd",
		"res://scenes/m2_sandbox.gd",
	]
	for sp: String in scripts:
		var raw: String = FileAccess.get_file_as_string(sp)
		var code_lines := PackedStringArray()
		for line: String in raw.split("\n"):
			var trimmed: String = line.strip_edges()
			if not trimmed.begins_with("#"):
				code_lines.append(line)
		var code: String = "\n".join(code_lines)
		for wid: String in weather_ids:
			_check(not code.contains(wid), "zero hardcoded weather_id '%s' in %s" % [wid, sp])


func _test_live_layer_preview_and_night_transition() -> void:
	var game: Node = (load(M2_SCENE_PATH) as PackedScene).instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var layer: WeatherVfxLayer = game.weather_vfx_layer
	_check(layer != null, "m2_sandbox exposes weather_vfx_layer")
	_check(layer.get_index() < game._view.get_index(), "weather_vfx_layer precedes GridView so z=2 sea_mid/sky_back renders behind bow/stern HULL_BACK(2)")
	_check(layer.get_layer_z_index("sky_back") <= Z_LAYER.HULL_BACK and layer.get_layer_z_index("sky_back") < Z_LAYER.CABIN_WALL, "sky_back strictly behind hull & cabins")
	_check(layer.get_layer_z_index("sea_mid") <= Z_LAYER.HULL_BACK and layer.get_layer_z_index("sea_mid") < Z_LAYER.CABIN_WALL and layer.get_layer_z_index("sea_mid") < Z_LAYER.SEA_FRONT,
		"sea_mid strictly behind bow/stern, cabins, and SEA_FRONT")
	_check(layer.get_layer_z_index("sea_surface") > Z_LAYER.SEA_FRONT and layer.get_layer_z_index("sea_surface") < Z_LAYER.UI_PREVIEW, "sea_surface above sea_front & below UI_PREVIEW")
	_check(layer.get_layer_z_index("screen_fore") < Z_LAYER.UI_PREVIEW, "screen_fore strictly below UI_PREVIEW/HUD")
	_check(layer.get_layer_z_index("screen_fore") > Z_LAYER.SEA_FRONT, "screen_fore above sea front")

	# Traverse all 8 VFX via F1 preview dropdown and confirm alpha + dynamic animation evolve cleanly
	var dbg: Control = game.debug_panel
	var vfx_menu: OptionButton = dbg._vfx_list
	_check(vfx_menu != null and vfx_menu.item_count == 9, "F1 VFX dropdown has auto + 8 profiles (got %d)" % (vfx_menu.item_count if vfx_menu != null else -1))

	var profiles_by_id: Dictionary = {}
	for p: Dictionary in layer.get_profiles():
		profiles_by_id[str(p.get("id", ""))] = p

	for i: int in range(1, vfx_menu.item_count):
		var pid: String = str(vfx_menu.get_item_metadata(i))
		var pinfo: Dictionary = profiles_by_id.get(pid, {}) as Dictionary
		var mode: String = str(pinfo.get("render_mode", ""))
		vfx_menu.select(i)
		dbg._select_vfx_profile(i)
		_check(layer.get_preview_profile_id() == pid, "preview active for " + pid)
		_check(layer.get_active_profile_ids() == [pid], "active profile matches preview " + pid)
		_check(layer.get_profile_alpha(pid) > 0.05, "preview alpha visible immediately for " + pid)
		var pos_before: Array[Vector2] = layer.get_profile_sprite_positions(pid)
		var sp_list: Array[Sprite2D] = layer.get_profile_sprites(pid)
		var rot_before: float = sp_list[0].rotation if not sp_list.is_empty() else 0.0
		var scale_before: Vector2 = sp_list[0].scale if not sp_list.is_empty() else Vector2.ONE
		var alpha_before: float = sp_list[0].modulate.a if not sp_list.is_empty() else 0.0
		var edge_fx: float = float(pinfo.get("edge_fade_x", 0.0))
		var bot_fy: float = float(pinfo.get("bottom_fade_y", 0.0))
		if edge_fx > 0.001 or bot_fy > 0.001:
			_check(not sp_list.is_empty() and sp_list[0].material is ShaderMaterial, "edge/bottom feather ShaderMaterial active for " + pid)
		else:
			_check(sp_list.is_empty() or not (sp_list[0].material is ShaderMaterial), "ShaderMaterial disabled when fade params are 0 for " + pid)
		# F1 即时触发校验（<= 0.15s 内可见）
		layer._process(0.12)
		var any_vis_now: bool = false
		var vis_count: int = 0
		for sp_chk: Sprite2D in sp_list:
			if sp_chk.visible:
				any_vis_now = true
				vis_count += 1
		_check(any_vis_now, "F1 preview shows sprite within 0.12s for " + pid)
		if mode == "surge_wave":
			_check(vis_count == 1, "surge_wave triggers single wide wave wall (vis=%d)" % vis_count)
		for _f: int in range(4):
			layer._process(0.15)
		var pos_after: Array[Vector2] = layer.get_profile_sprite_positions(pid)
		var rot_after: float = sp_list[0].rotation if not sp_list.is_empty() else 0.0
		var scale_after: Vector2 = sp_list[0].scale if not sp_list.is_empty() else Vector2.ONE
		var alpha_after: float = sp_list[0].modulate.a if not sp_list.is_empty() else 0.0
		if mode == "static_edge_frost":
			var static_x: bool = not pos_before.is_empty() and absf(pos_before[0].x - pos_after[0].x) < 0.01
			_check(static_x and absf(alpha_after - alpha_before) > 0.001, "static_edge_frost stays horizontally fixed while breathing for " + pid)
		elif mode == "sea_suction_sway":
			var hull_bounds: Rect2 = layer._compute_hull_span()
			var offset_ok: bool = not pos_after.is_empty() and (pos_after[0].x > hull_bounds.end.x + 120.0 or pos_after[0].x < hull_bounds.position.x - 120.0)
			var breathing: bool = scale_before.distance_to(scale_after) > 0.002 and absf(rot_after) < 0.001
			_check(offset_ok and breathing and layer.get_profile_pivot_nodes(pid).is_empty(),
				"sea_suction_sway sits in open flank sea with horizontal suction breathing and no spinning disc for " + pid)
		else:
			var moved: bool = absf(rot_after - rot_before) > 0.01
			for j: int in range(mini(pos_before.size(), pos_after.size())):
				if pos_before[j].distance_to(pos_after[j]) > 0.05:
					moved = true
					break
			_check(moved, "dynamic motion updates sprite position/rotation for " + pid)
		if mode == "surge_wave" and not sp_list.is_empty():
			var flip_first: bool = sp_list[0].flip_h
			var flipped_next: bool = false
			for _wf: int in range(45):
				layer._process(0.20)
				if sp_list[0].visible and sp_list[0].flip_h != flip_first:
					flipped_next = true
					break
			_check(flipped_next, "surge_wave alternates flip_h on subsequent wave cycle")

	# Revert to Auto and check crisis pulse hook
	vfx_menu.select(0)
	dbg._select_vfx_profile(0)
	_check(layer.get_preview_profile_id() == "", "auto mode clears preview override")
	layer.trigger_crisis_pulse(0.95)
	_check(layer.get_crisis_pulse() >= 0.9, "crisis pulse hook activates")
	layer._process(0.5)
	_check(layer.get_crisis_pulse() < 0.9, "crisis pulse decays smoothly")

	# Night weather binding activation check (read dynamically from JSON without hardcoding weather IDs)
	var bindings: Dictionary = layer.get_weather_bindings()
	var sample_wid: String = ""
	var sample_expected: Array = []
	for wk: Variant in bindings.keys():
		var arr: Array = bindings[wk] as Array
		if not arr.is_empty():
			sample_wid = str(wk)
			sample_expected = arr
			break
	_check(not sample_wid.is_empty(), "found non-empty weather binding in JSON")
	game._weather.override_forecast(StringName(sample_wid))
	game._cycle.force_next_phase() # DAY -> NIGHT
	await get_tree().process_frame
	for _f2: int in range(6):
		layer._process(0.15)
	var night_active: Array[String] = layer.get_active_profile_ids()
	for exp_pid_var: Variant in sample_expected:
		var exp_pid: String = str(exp_pid_var)
		_check(night_active.has(exp_pid), "night activates bound VFX '%s' for weather '%s'" % [exp_pid, sample_wid])
		_check(layer.get_profile_alpha(exp_pid) > 0.1, "night VFX alpha fades in for " + exp_pid)

	game.queue_free()
	await get_tree().process_frame
