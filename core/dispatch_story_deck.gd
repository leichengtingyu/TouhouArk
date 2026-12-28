extends RefCounted
## 航程探查牌库：只让在船组合进入双人池，遍历未见牌后才循环。

var seen: Dictionary = {}
var recent: Array[String] = []


func restore(raw_seen: Variant = {}, raw_recent: Variant = []) -> void:
	seen = raw_seen.duplicate() if raw_seen is Dictionary else {}
	recent.clear()
	if raw_recent is Array:
		for item: Variant in raw_recent:
			recent.append(str(item))
	while recent.size() > 3:
		recent.pop_front()


func _in_cooldown(card_id: String, day: int) -> bool:
	if not recent.is_empty() and recent.back() == card_id:
		return true
	return recent.has(card_id) and day - int(seen.get(card_id, day)) < 3


func _all_onboard(card: Dictionary, is_member: Callable) -> bool:
	var members: Array = card.get("dispatch_crew_ids", [])
	if members.size() < 2:
		return false
	for member: Variant in members:
		if not is_member.call(StringName(str(member))):
			return false
	return true


func select(duo_cards: Array[Dictionary], solo_cards: Array[Dictionary], day: int, is_member: Callable) -> Dictionary:
	var onboard: Array[Dictionary] = []
	for card: Dictionary in duo_cards:
		if _all_onboard(card, is_member):
			onboard.append(card)
	var eligible: Array[Dictionary] = onboard + solo_cards
	var unseen: Array[Dictionary] = []
	for card: Dictionary in eligible:
		if not seen.has(str(card.get("id", ""))):
			unseen.append(card)
	if not unseen.is_empty():
		eligible = unseen
	var duo: Array[Dictionary] = []
	var solo: Array[Dictionary] = []
	for card: Dictionary in eligible:
		if _in_cooldown(str(card.get("id", "")), day):
			continue
		if onboard.has(card):
			duo.append(card)
		else:
			solo.append(card)
	if not duo.is_empty():
		solo.clear()
	return {"duo": duo, "solo": solo}


func record(id: String, day: int) -> void:
	seen[id] = day
	recent.append(id)
	if recent.size() > 3:
		recent.pop_front()
