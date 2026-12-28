extends RefCounted
## 在船人数为 3 时开始阶梯；前两次招募与已有前三人原价完全一致。

static func surcharge(onboard_count: int) -> Vector2i:
	var step: int = maxi(onboard_count - 2, 0)
	return Vector2i(4 * step * (step + 1), step)


static func is_recruitment(option: Dictionary) -> bool:
	for effect: Dictionary in option.get("effects", []):
		if str(effect.get("type", "")) == EventCardRegistry.EFF_RECRUIT:
			return true
	return false


static func cost(option: Dictionary) -> Vector2i:
	var total := Vector2i.ZERO
	for effect: Dictionary in option.get("effects", []):
		var amount: int = int(effect.get("params", {}).get("amount", 0))
		if str(effect.get("type", "")) == EventCardRegistry.EFF_ADD_SCRAP:
			total.x += maxi(-amount, 0)
		elif str(effect.get("type", "")) == EventCardRegistry.EFF_ADD_SPIRIT_JADE:
			total.y += maxi(-amount, 0)
	return total


static func apply(option: Dictionary, onboard_count: int) -> void:
	var extra: Vector2i = surcharge(onboard_count)
	if extra == Vector2i.ZERO or not is_recruitment(option):
		return
	var base: Vector2i = cost(option)
	var total: Vector2i = base + extra
	var conditions: Array = option.get("conditions", [])
	var effects: Array = option.get("effects", [])
	for resource: Array in [[EventCardRegistry.COND_MIN_SCRAP, EventCardRegistry.EFF_ADD_SCRAP, total.x, extra.x], [EventCardRegistry.COND_MIN_SPIRIT_JADE, EventCardRegistry.EFF_ADD_SPIRIT_JADE, total.y, extra.y]]:
		var found: bool = false
		for condition: Dictionary in conditions:
			if str(condition.get("type", "")) == resource[0]:
				condition.params.amount = maxi(int(condition.params.amount) + int(resource[3]), int(resource[2]))
				found = true
		if not found:
			conditions.append({"type": resource[0], "params": {"amount": resource[2]}})
		# Extend the original debit, preserving the card effect order.
		var has_debit: bool = false
		for effect: Dictionary in effects:
			if str(effect.get("type", "")) == resource[1] and int(effect.get("params", {}).get("amount", 0)) < 0:
				effect.params.amount = int(effect.params.amount) - int(resource[3])
				has_debit = true
				break
		if not has_debit:
			effects.push_front({"type": resource[1], "params": {"amount": -int(resource[3])}})
	option["conditions"] = conditions
	option["effects"] = effects
	var hint: String = str(option.get("effect_hint", ""))
	hint = hint.replace("奉纳玉 -%d" % base.y, "奉纳玉 -%d" % total.y).replace("废料 -%d" % base.x, "废料 -%d" % total.x)
	if not hint.contains("废料 -%d" % total.x) or not hint.contains("奉纳玉 -%d" % total.y):
		hint = "废料 -%d · 奉纳玉 -%d · 同伴登船" % [total.x, total.y]
	option["effect_hint"] = hint


static func can_pay(option: Dictionary, economy: ScrapEconomy) -> bool:
	var price: Vector2i = cost(option)
	return price == Vector2i.ZERO or (economy != null and economy.can_afford(price.x) and economy.can_spend_spirit_jade(price.y))


static func card_quote(card: Dictionary, onboard_count: int) -> Vector2i:
	for option: Dictionary in card.get("options", []):
		if is_recruitment(option):
			var priced: Dictionary = option.duplicate(true)
			apply(priced, onboard_count)
			return cost(priced)
	return Vector2i.ZERO
