
class_name BlockCatalog
extends RefCounted
## 方块定义目录：把 data/blocks_data.json 读成 { id: BlockDefinition }。
##
## 只做“数据供给”，不碰网格、不碰节点表现；表现见 block_visual.gd。

const DEFAULT_PATH: String = ConfigLoader.BLOCKS_DATA_PATH
const GENERAL_DIR := "res://data/blocks/general"
const FORTRESS_DIR := "res://data/blocks/fortress"
const SIGNATURE_DIR := "res://data/blocks/signature"
const EDGE_DIR := "res://data/blocks/edges"


static func load_edges() -> Dictionary:
	var edges := {}
	for entry: Dictionary in CardLoader.load_card_entries(EDGE_DIR).cards:
		var kind: String = entry.get("edge_kind", "")
		var card := _parse(entry)
		if kind.is_empty() or card == null or edges.has(kind):
			push_error("Invalid or duplicate edge cartridge: %s" % kind)
			continue
		edges[kind] = card
	return edges


static func owner(entry: Dictionary) -> String:
	return str(entry.get("required_crew_onboard", entry.get("owner_crew_id", entry.get("signature_for", "")))).strip_edges()


static func furniture_data(path: String = DEFAULT_PATH, directory: String = SIGNATURE_DIR, general: String = GENERAL_DIR) -> Dictionary:
	var data := ConfigLoader.load_dict(path)
	if path != DEFAULT_PATH and directory == SIGNATURE_DIR:
		return data
	var seen := {}
	for list: String in ["blocks", "milestone_blocks"]:
		for item: Dictionary in data.get(list, []):
			seen[item.id] = true
	var extras: Array = data.get("milestone_blocks", [])
	for device: Dictionary in ConfigLoader.load_dict("res://data/m2_config.json").get("blocks_extra", []):
		seen[device.id] = true
	for folder in [general, FORTRESS_DIR, directory, ContraptionChipRuntime.DATA_PATH]:
		if folder == FORTRESS_DIR and not DirAccess.dir_exists_absolute(folder):
			continue
		var entries: Array[Dictionary] = ContraptionChipRuntime.load_oddity_entries(folder) if folder == ContraptionChipRuntime.DATA_PATH else CardLoader.load_card_entries(folder).cards
		for entry: Dictionary in entries:
			var id := str(entry.get("id", "")).strip_edges()
			if id == "" or seen.has(id) or (folder == directory and owner(entry).is_empty()) or _parse(entry) == null:
				push_error("Invalid or duplicate furniture card in %s: %s" % [folder, id])
				continue
			seen[id] = true
			entry.build_tab = "special"
			entry.general = (folder == general or folder == FORTRESS_DIR or folder == ContraptionChipRuntime.DATA_PATH)
			if folder == FORTRESS_DIR and not entry.has("build_group"):
				entry.build_group = "fortress"
			entry.id = id
			if entry.general and not entry.has("motif"):
				entry.motif = "plaque"
			if entry.get("size") is Array and entry["size"].size() == 2:
				entry["size"] = {"x": entry["size"][0], "y": entry["size"][1]}
			extras.append(entry)
	data.milestone_blocks = extras
	return data


const MAX_SIZE: int = 16


## 读取全部方块定义，返回 { StringName id: BlockDefinition }。
## overrides 是 M2 的覆盖配置（显示名 / 槽位层 / 原子词条），不改 M1 的 blocks_data.json。
## extras 是 M2 追加的全新方块条目（同样不写进 M1 的 blocks_data.json）。
static func load_all(
	path: String = DEFAULT_PATH,
	overrides: Dictionary = {},
	extras: Array = []
) -> Dictionary:
	var data: Dictionary = ConfigLoader.load_dict(path)
	var result: Dictionary = {}

	var raw_blocks: Variant = data.get("blocks", null)
	if typeof(raw_blocks) != TYPE_ARRAY:
		push_error("BlockCatalog: %s 缺少 blocks 数组" % path)
		return result

	var blocks: Array = raw_blocks
	for entry in blocks:
		if typeof(entry) != TYPE_DICTIONARY:
			push_warning("BlockCatalog: 跳过非对象条目")
			continue
		var definition: BlockDefinition = _parse(entry as Dictionary)
		if definition == null:
			continue
		if overrides.has(definition.id):
			_apply_override(definition, overrides[definition.id] as Dictionary)
		result[definition.id] = definition

	# M2 追加的方块（不污染 M1 的 blocks_data.json）。
	for entry: Variant in extras:
		if typeof(entry) != TYPE_DICTIONARY:
			push_warning("BlockCatalog: 跳过非对象 extras 条目")
			continue
		var extra_source: Dictionary = entry as Dictionary
		var extra_definition: BlockDefinition = _parse(extra_source)
		if extra_definition == null:
			continue
		if result.has(extra_definition.id):
			push_error("Duplicate block: %s" % extra_definition.id)
			continue
		result[extra_definition.id] = extra_definition

	if result.is_empty():
		push_error("BlockCatalog: %s 没有解析出任何方块定义" % path)
	return result


## 从目录里取一个定义；不存在返回 null。
static func tier_facilities(catalog: Dictionary, tier: int) -> PackedStringArray:
	var names := PackedStringArray()
	for card: BlockDefinition in catalog.values():
		if card.required_hull_tier == tier and card.owner_crew_id == &"" and not card.hide_from_build_bar:
			names.append(card.display_name)
	names.sort()
	return names


static func get_definition(catalog: Dictionary, block_id: StringName) -> BlockDefinition:
	if not catalog.has(block_id):
		return null
	return catalog[block_id] as BlockDefinition


## 套用 M2 覆盖：显示名、槽位层、原子词条。
static func _apply_override(definition: BlockDefinition, override: Dictionary) -> void:
	if override.has("display_name"):
		definition.display_name = str(override["display_name"])
	if override.has("slot_layer"):
		definition.slot_layer = StringName(str(override["slot_layer"]))
	if override.has("traits"):
		var traits: Array[String] = []
		for value: Variant in override["traits"] as Array:
			traits.append(str(value))
		definition.traits = traits
	if override.has("placement_zone"):
		var zones: Array[String] = _parse_placement_zone(override["placement_zone"])
		if not zones.is_empty():
			definition.placement_zone = zones
	if override.has("allows_platform_pass") and override["allows_platform_pass"] is bool:
		definition.allows_platform_pass = bool(override["allows_platform_pass"])


static func _parse(entry: Dictionary) -> BlockDefinition:
	var id_text: String = str(entry.get("id", ""))
	if id_text.is_empty():
		push_error("BlockCatalog: 方块条目缺少 id")
		return null

	var definition: BlockDefinition = BlockDefinition.new()
	definition.id = StringName(id_text)
	definition.display_name = str(entry.get("display_name", entry.get("name", id_text)))

	var raw_size: Variant = entry.get("size", [1, 1])
	if not entry.has("size") and (entry.has("width") or entry.has("height")):
		raw_size = {"x": entry.get("width", 1), "y": entry.get("height", 1)}
	elif raw_size is Array and raw_size.size() == 2:
		raw_size = {"x": raw_size[0], "y": raw_size[1]}
	if not raw_size is Dictionary:
		return null
	for key in ["x", "y"]:
		var n: Variant = raw_size.get(key, 1)
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or n < 1 or n > MAX_SIZE or int(n) != n:
			return null
	definition.size = Vector2i(raw_size.get("x", 1), raw_size.get("y", 1))
	if entry.has("cell_offsets"):
		definition.cell_offsets = CellFootprint.parse(entry.cell_offsets, definition.size)
		if definition.cell_offsets.is_empty():
			return null
	if not ContraptionChipRuntime.configure_card(definition, entry):
		return null

	definition.speed_multiplier = maxf(float(entry.get("speed_multiplier", 1.0)), 0.0)
	for field: String in ["passable", "blocks_water", "occludes_porthole"]:
		var value: Variant = entry.get(field, definition.get(field))
		if not value is bool:
			return null
		definition.set(field, value)
	if entry.get("weight_class", "heavy") not in ["light", "heavy"]:
		return null
	definition.weight_class = entry.get("weight_class", "heavy")
	for field: String in ["art_width_ratio", "art_contrast"]:
		var value: Variant = entry.get(field, 1.0)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or value <= 0.0 or value > 1.0:
			return null
		definition.set(field, float(value))
	var group: Variant = entry.get("exclusive_group", "")
	var lock_mode: Variant = entry.get("exclusive_lock_mode", "")
	if not group is String or lock_mode not in ["", "permanent_run"]:
		return null
	definition.exclusive_group = group.strip_edges()
	definition.exclusive_lock_mode = lock_mode
	if lock_mode == "permanent_run" and definition.exclusive_group.is_empty():
		return null

	var color_text: String = str(entry.get("color", "#FFFFFF"))
	definition.color = Color.html(color_text) if Color.html_is_valid(color_text) else Color.WHITE
	definition.note = str(entry.get("note", ""))
	for field: String in ["is_power_source", "consumes_power", "hide_from_build_bar",
			"structure_back", "full_cell_art", "wall_mounted", "open_sky_only", "outer_edge_only", "bottom_deck_only", "span_decks",
			"allows_platform_pass", "enables_workshop_crafting", "face_outward_on_cantilever", "outermost_sea_edge_only", "night_salvage_requires_power"]:
		if typeof(entry.get(field, false)) != TYPE_BOOL:
			return null
		definition.set(field, entry.get(field, false))
	var raw_facing: Variant = entry.get("default_facing", "left")
	if not (raw_facing is String):
		return null
	var facing_clean: String = (raw_facing as String).strip_edges().to_lower()
	if facing_clean not in ["left", "right"]:
		return null
	definition.default_facing = facing_clean
	var raw_salvage: Variant = entry.get("night_salvage_scrap", 0)
	if typeof(raw_salvage) not in [TYPE_INT, TYPE_FLOAT] or raw_salvage < 0 or int(raw_salvage) != raw_salvage:
		return null
	definition.night_salvage_scrap = int(raw_salvage)
	var raw_tier_tex: Variant = entry.get("tier_texture_paths", {})
	if not (raw_tier_tex is Dictionary):
		return null
	var parsed_tier_tex: Dictionary = {}
	for tk: Variant in (raw_tier_tex as Dictionary).keys():
		var tkey: String = str(tk).strip_edges()
		var tpath: String = str((raw_tier_tex as Dictionary)[tk]).strip_edges()
		if not tkey.is_empty() and not tpath.is_empty():
			parsed_tier_tex[tkey] = tpath
	definition.tier_texture_paths = parsed_tier_tex
	definition.required_hull_tier = maxi(1, int(entry.get("required_hull_tier", 1)))
	definition.external_mount_floor = int(entry.get("external_mount_floor", -1))
	definition.build_group = str(entry.get("build_group", "")).strip_edges()
	definition.placement_zone = _parse_placement_zone(entry.get("placement_zone", null))
	if bool(entry.get("cantilever_only", false)):
		definition.placement_zone = ["cantilever"]
	if definition.placement_zone.is_empty():
		return null
	definition.clears_internal_h_edges = definition.size.y > GridModel.ROWS_PER_DECK or entry.get("clears_internal_h_edges", false) == true
	var glow: Variant = entry.get("outline_glow", {})
	if glow is Dictionary and Color.html_is_valid(str(glow.get("color", ""))):
		definition.outline_glow = glow.duplicate()
	var deck_span: Variant = entry.get("deck_span", 0)
	if typeof(deck_span) not in [TYPE_INT, TYPE_FLOAT] or deck_span < 0 or deck_span > definition.size.y or int(deck_span) != deck_span:
		return null
	if deck_span > 0 and (not definition.span_decks or deck_span < 2):
		return null
	definition.deck_span = int(deck_span)
	for field: String in ["power_range_x", "power_range_y", "power_capacity", "power_trip_threshold_bonus_pct"]:
		var n: Variant = entry.get(field, 0)
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or n < 0:
			return null
		if field == "power_trip_threshold_bonus_pct":
			definition.power_trip_threshold_bonus_pct = float(n)
		elif int(n) == n:
			definition.set(field, int(n))
		else:
			return null
	for field in ["weight", "buoyancy_bonus", "span_stress_reduction", "structural_support", "pump_rate_mult", "power_draw"]:
		if not entry.has(field):
			continue
		var n: Variant = entry[field]
		if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or n < 0:
			return null
		if field == "power_draw":
			if n < 1 or int(n) != n:
				return null
			definition.power_draw = int(n)
		else:
			definition.set(field, float(n))
	if not entry.get("traits", []) is Array:
		return null
	_apply_override(definition, entry)
	if entry.get("interlock_reset_scope", "") not in ["", "ship"]:
		return null
	definition.interlock_reset_scope = entry.get("interlock_reset_scope", "")
	if definition.wall_mounted:
		definition.slot_layer = GridModel.SLOT_WALL_MOUNT
	if not _parse_portal_link(entry.get("portal_link", {}), definition):
		return null
	if definition.open_sky_only and not definition.traits.has("open_sky_only"):
		definition.traits.append("open_sky_only")
	definition.motif = str(entry.get("motif", ""))
	definition.owner_crew_id = StringName(owner(entry))
	definition.art_key = str(entry.get("sprite", entry.get("art_key", ""))).strip_edges()
	var tab_str: String = str(entry.get("build_tab", "normal")).strip_edges()
	definition.build_tab = tab_str if tab_str != "" else "normal"
	definition.short_name = str(entry.get("short_name", "")).strip_edges()
	if not entry.get("unlock_quote", "") is String:
		return null
	definition.unlock_quote = str(entry.get("unlock_quote", "")).strip_edges()
	definition.description = str(entry.get("description", "")).strip_edges()
	return definition


## 摆放域字段：缺失时默认 indoor；仅允许四种通用域且去重保序。
static func _parse_placement_zone(raw: Variant) -> Array[String]:
	var zones: Array[String] = []
	if raw == null:
		zones.append("indoor")
		return zones
	if not raw is Array:
		return []
	for value: Variant in raw as Array:
		if not value is String:
			return []
		var zone: String = (value as String).strip_edges().to_lower()
		if zone not in ["indoor", "roof", "external_mount", "cantilever"]:
			return []
		if not zones.has(zone):
			zones.append(zone)
	return zones


static func _parse_portal_link(raw: Variant, definition: BlockDefinition) -> bool:
	if not raw is Dictionary:
		return false
	var link := definition.portal_link
	var enabled: Variant = raw.get("enabled", false)
	var group: Variant = raw.get("group", "")
	if not enabled is bool or not group is String:
		return false
	link.enabled = enabled
	link.group = StringName(group.strip_edges())
	for field: String in ["cooldown_sec", "path_cost_cells"]:
		var value: Variant = raw.get(field, link.get(field))
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or value <= 0:
			return false
		link.set(field, float(value))
	return not link.enabled or (link.group != &"" and definition.passable)


static func state_art() -> Dictionary:
	var result := {}
	var data := furniture_data()
	for entry: Dictionary in data.blocks + data.milestone_blocks + ConfigLoader.load_dict("res://data/m2_config.json").blocks_extra:
		if entry.has("state_art"):
			result[StringName(entry.id)] = entry.state_art
	return result
