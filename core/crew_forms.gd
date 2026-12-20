class_name CrewForms
extends RefCounted
## Rebuild from registry cards, never from a previously evolved card.
var cards := {}
var prefer_base := {}
var events: EventSystem


func load_cards(path: String = "res://data/crew_evolutions") -> bool:
	var result := CardLoader.load_card_entries(path)
	var loaded := {}
	for entry: Dictionary in result.cards:
		var id := StringName(entry.get("card_id", entry.get("id", "")))
		var form: Variant = entry.get("signature_evolution")
		if id == &"" or loaded.has(id) or not form is Dictionary:
			return false
		if str(form.get("required_block_id", "")).is_empty() or not form.get("alternate_block_ids", []) is Array:
			return false
		for block_id: Variant in form.get("alternate_block_ids", []):
			if not block_id is String or block_id.is_empty():
				return false
		if not form.get("min_stats", {}) is Dictionary:
			return false
		for value: Variant in form.get("min_stats", {}).values():
			if not (value is float or value is int):
				return false
		if not form.get("remove_trait_types", []) is Array or not form.get("add_or_replace_traits", []) is Array:
			return false
		for chip: Variant in form.get("add_or_replace_traits", []):
			if CrewTraits.normalize_trait_entry(chip).is_empty():
				return false
		loaded[id] = form
	if not result.errors.is_empty():
		return false
	cards = loaded
	return true


func available(crew: CrewSystem, id: StringName) -> bool:
	if not cards.has(id) or not crew.is_onboard(id):
		return false
	var spec: Dictionary = cards[id]
	var required := required_blocks(spec)
	# 隐藏/废弃旧卡（hide_from_build_bar）不得触发或锁死进化；仅现役专武计入进化判定。
	var active_required: Array = required.filter(func(block_id: String) -> bool:
		return not block_id.is_empty() and not crew.is_legacy_block(StringName(block_id)))
	if active_required.is_empty():
		active_required = required
	if not active_required.any(func(block_id: String) -> bool: return crew.count_built_blocks(StringName(block_id)) > 0):
		return false
	var flag := str(spec.get("required_flag", ""))
	if flag != "" and (events == null or not events.has_flag(flag)):
		return false
	var stats: Dictionary = crew.get_registry().get_card(id).stats
	for key: String in spec.get("min_stats", {}):
		if not stats.has(key) or stats[key] < spec.min_stats[key]:
			return false
	return true


static func required_blocks(spec: Dictionary) -> Array:
	return [spec.get("required_block_id", "")] + spec.get("alternate_block_ids", [])


static func _matches(a: Dictionary, b: Dictionary) -> bool:
	return a.type == b.type and a.get("target") == b.get("target") and a.get("stat_key") == b.get("stat_key")


func compose(base: Dictionary, evolved: bool) -> Dictionary:
	var card := base.duplicate(true)
	card.form_id = ""
	if not evolved:
		return card
	var spec: Dictionary = cards[base.id]
	card.form_id = str(spec.get("id", spec.required_block_id))
	card.form_art_key = str(spec.get("art_key", spec.get("art_prefix", "")))
	var traits: Array = []
	for chip: Dictionary in base.traits:
		if not spec.get("remove_trait_types", []).has(chip.type):
			traits.append(chip)
	for raw: Variant in spec.get("add_or_replace_traits", []):
		var chip := CrewTraits.normalize_trait_entry(raw)
		for i: int in range(traits.size() - 1, -1, -1):
			if _matches(traits[i], chip):
				traits.remove_at(i)
		traits.append(chip)
	card.traits = traits
	return card


# An explicit base selection survives a rebuild. A missing prerequisite only
# suspends automatic evolution until the furniture is back.
func restore_choice(id: String, form_id: String) -> void:
	if not cards.has(id) or form_id.is_empty():
		return
	var spec: Dictionary = cards[id]
	prefer_base[id] = form_id != str(spec.get("id", spec.required_block_id))
