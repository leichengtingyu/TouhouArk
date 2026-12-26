extends RefCounted
## 角色/羁绊悬停文案统一生成器（纯静态、零节点依赖、零角色硬编码）。
## 供选人界面、局内队员栏、世界设备悬停卡与羁绊徽章共用，保证同一数据真源。

const STAT_LABELS := {
	"crew.bail_speed": "舀水效率",
	"crew.move_speed": "移动速度",
	"crew.repair_speed": "抢修效率",
	"crew.reset_seconds": "复电耗时",
	"dawn_drain_ratio": "黎明排水比",
	"hull_damage_evade_chance": "幸运闪避船体损伤",
	"hull_damage_taken_mult": "船体所受伤害",
	"inflow": "破口/外缘舱浪压进水",
	"leak_inflow_rate": "破洞进水速率",
	"power_surge_trip_chance": "雷暴浪涌跳闸概率",
	"power_trip_delay_seconds": "跳闸延时缓冲",
	"power_trip_threshold_pct": "跳闸阈值",
	"pump_efficiency": "泵效",
	"scrap_cost_mult": "建造废料消耗",
	"scrap_daily_bonus": "日结废料",
	"scrap_gain_mult": "废料获取",
}


static func _signed_pct(ratio: float) -> String:
	var pct: int = int(roundi(ratio * 100.0))
	return "%+d%%" % pct


## 把一条协同/词条修饰器转成直白中文数值（例： 抢修效率 +3%）。
static func format_modifier(effect: Dictionary) -> String:
	var stat_key: String = str(effect.get("stat_key", ""))
	var label: String = str(STAT_LABELS.get(stat_key, stat_key))
	var op: String = str(effect.get("op", "ADD")).to_upper()
	var value: float = float(effect.get("value", 0.0))
	if op == "MULT":
		return "%s %s" % [label, _signed_pct(value)]
	if op == "OVERRIDE":
		return "%s 固定为 %s" % [label, _format_add_value(stat_key, value)]
	return "%s %s" % [label, _format_add_value(stat_key, value)]


static func _format_add_value(stat_key: String, value: float) -> String:
	if stat_key == "power_trip_delay_seconds":
		return "%+.1fs" % value
	if stat_key == "scrap_daily_bonus":
		return "%+d 废料" % int(roundi(value))
	if stat_key == "power_trip_threshold_pct":
		return "%+d%%" % int(roundi(value))
	if stat_key in ["hull_damage_evade_chance", "power_surge_trip_chance", "dawn_drain_ratio"]:
		return "%+d%%" % int(roundi(value * 100.0))
	return "%+d" % int(roundi(value)) if is_equal_approx(value, roundf(value)) else "%+.1f" % value


static func _with_polarity(text: String, positive: bool) -> String:
	return ("正面：" if positive else "负面：") + text


## 无固有词条角色的正式说明（仅描述真实基准机制，不含任何内部术语或机械回退语）。
static func no_trait_description() -> String:
	return "均衡稳健，无额外词条与负面惩罚；抢修、舀水与移动保持标准效率，复电合闸更快"


## 角色固有词条逐条说明（正负面均明写，含具体数值）。
static func describe_trait(trait_data: Dictionary) -> String:
	var trait_type: String = str(trait_data.get("type", ""))
	match trait_type:
		CrewTraits.TRAIT_COMPARTMENT_PUMP_AURA:
			var bonus: float = float(trait_data.get("pump_efficiency_bonus", CrewTraits.DEFAULT_PUMP_EFFICIENCY_BONUS))
			return _with_polarity("同舱泵效光环 %s（随所在分舱迁移）" % _signed_pct(bonus), bonus >= 0.0)
		CrewTraits.TRAIT_COMPARTMENT_STAT_AURA:
			var stat_key: String = str(trait_data.get("stat_key", ""))
			var op_str: String = str(trait_data.get("op", "ADD")).to_upper()
			var raw_value: float = float(trait_data.get("value", 0.0))
			var shown_value: float = raw_value * 100.0 if op_str == "MULT" else raw_value
			var value_text: String = "%+d%%" % int(roundi(shown_value))
			var polarity: bool = true
			match stat_key:
				"leak_inflow_rate", "power_surge_trip_chance":
					polarity = raw_value <= 0.0
					return _with_polarity("所在分舱进水 %s" % value_text if stat_key == "leak_inflow_rate" else "雷暴浪涌跳闸概率 %s" % value_text, polarity)
				"pump_efficiency":
					polarity = raw_value >= 0.0
					var suffix: String = "" if polarity else "（未进化惩罚）"
					return _with_polarity("所在分舱泵效 %s%s" % [value_text, suffix], polarity)
				"power_trip_threshold_pct":
					polarity = raw_value >= 0.0
					return _with_polarity("所在分舱跳闸阈值 %s" % value_text, polarity)
			polarity = raw_value >= 0.0
			return _with_polarity("所在分舱增益 %s" % value_text, polarity)
		CrewTraits.TRAIT_WADING_SLIP_TIMER:
			return _with_polarity("深水易滑：水位 ≥%d%% 连续移动 %.1f 秒打滑 %.1f 秒" % [
				int(roundi(float(trait_data.get("min_water_pct", CrewTraits.DEFAULT_SLIP_MIN_WATER_PCT)))),
				float(trait_data.get("trigger_sec", CrewTraits.DEFAULT_SLIP_TRIGGER_SEC)),
				float(trait_data.get("stun_sec", CrewTraits.DEFAULT_SLIP_STUN_SEC))], false)
		CrewTraits.TRAIT_FLOOD_WADE_IMMUNITY:
			return _with_polarity("免涉水减速与打滑", true)
		CrewTraits.TRAIT_DRY_WORK_BONUS:
			var dry_bonus: float = float(trait_data.get("repair_speed_bonus", 0.20))
			return _with_polarity("干舱快修：水位 ≤%d%% 时修补 %s" % [
				int(roundi(float(trait_data.get("max_water_pct", 20.0)))), _signed_pct(dry_bonus)], dry_bonus >= 0.0)
		CrewTraits.STREAK:
			var streak_bonus: float = float(trait_data.get("bonus_per_stack", 0.05))
			return _with_polarity("连修加速：每层修补 %s（上限 %d 层）" % [
				_signed_pct(streak_bonus), int(trait_data.get("max_stacks", 3))], streak_bonus >= 0.0)
		CrewTraits.SURGE:
			var repair_mult: float = float(trait_data.get("repair_speed_mult", 1.0))
			var bail_mult: float = float(trait_data.get("bail_speed_mult", 1.0))
			return _with_polarity("危急爆发：水位 ≥%d%% 或倾覆危机时修补 %s、舀水 %s" % [
				int(roundi(float(trait_data.get("flood_ratio_threshold", 0.55)) * 100.0)),
				_signed_pct(repair_mult - 1.0), _signed_pct(bail_mult - 1.0)], repair_mult >= 1.0 and bail_mult >= 1.0)
		CrewTraits.GUARDIAN:
			var trip_bonus: float = float(trait_data.get("local_trip_threshold_bonus", 8.0))
			var reset_mult: float = float(trait_data.get("reset_speed_mult", 1.0))
			return _with_polarity("护电专精：所在分舱跳闸阈值 %+d%%，复电耗时 %s" % [
				int(roundi(trip_bonus)), _signed_pct(1.0 - reset_mult)], trip_bonus >= 0.0 and reset_mult >= 1.0)
		CrewTraits.TRAIT_WATER_PHOBIA_SLOW:
			return _with_polarity("怕水：水位 ≥%d%% 时移速 ×%.2f 并强制惊慌" % [
				int(roundi(float(trait_data.get("min_water_pct", 25.0)))),
				float(trait_data.get("speed_mult", 0.55))], false)
	return _with_polarity("特殊能力加成", true)


static func describe_traits(card: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var raw_traits: Variant = card.get("traits", [])
	if raw_traits is Array:
		for trait_var: Variant in raw_traits as Array:
			if trait_var is Dictionary:
				var line: String = describe_trait(trait_var as Dictionary)
				if line != "":
					lines.append("· " + line)
	if lines.is_empty():
		lines.append("· " + no_trait_description())
	return lines


## 专属进化的现役所需设施 ID：与 CrewForms.available 同口径（required + alternate 合并，过滤隐藏旧卡后非空才采用）。
static func evolution_active_block_ids(form_spec: Dictionary, crew: Variant = null) -> Array[String]:
	var all_ids: Array[String] = []
	var raw_list: Array = [form_spec.get("required_block_id", "")]
	var alt_v: Variant = form_spec.get("alternate_block_ids", [])
	if alt_v is Array:
		raw_list.append_array(alt_v as Array)
	for item: Variant in raw_list:
		var s: String = str(item).strip_edges()
		if s != "" and not all_ids.has(s):
			all_ids.append(s)
	if crew != null and crew.has_method("is_legacy_block"):
		var active: Array[String] = []
		for bid: String in all_ids:
			if not bool(crew.call("is_legacy_block", StringName(bid))):
				active.append(bid)
		if not active.is_empty():
			return active
		if not all_ids.is_empty():
			return all_ids
	var ids: Array[String] = []
	var alternates: Variant = form_spec.get("alternate_block_ids", [])
	if alternates is Array and not (alternates as Array).is_empty():
		for item: Variant in alternates as Array:
			var s: String = str(item).strip_edges()
			if s != "" and not ids.has(s):
				ids.append(s)
	else:
		var req: String = str(form_spec.get("required_block_id", "")).strip_edges()
		if req != "":
			ids.append(req)
	return ids


static func evolution_condition_text(form_spec: Dictionary, block_name_lookup: Callable = Callable(), crew: Variant = null) -> String:
	if form_spec.is_empty():
		return ""
	var required_names := PackedStringArray()
	for block_id: String in evolution_active_block_ids(form_spec, crew):
		var shown: String = block_id
		if block_name_lookup.is_valid():
			var resolved: Variant = block_name_lookup.call(block_id)
			if resolved is String and str(resolved).strip_edges() != "":
				shown = str(resolved)
		required_names.append(shown)
	var parts := PackedStringArray()
	if not required_names.is_empty():
		parts.append("建成 " + " / ".join(required_names) + " 即自动觉醒进化")
	for stat_key: String in (form_spec.get("min_stats", {}) as Dictionary).keys():
		parts.append("%s ≥ %s" % [str(STAT_LABELS.get(str(stat_key), str(stat_key))), str((form_spec.get("min_stats", {}) as Dictionary)[stat_key])])
	if str(form_spec.get("required_flag", "")) != "":
		parts.append("完成关联事件")
	return "进化条件：" + " · ".join(parts)


const DEFAULT_MAX_INACTIVE_SYNERGIES: int = 4


static func _short_partner_name(partner_card: Dictionary, fallback_id: String) -> String:
	var full: String = str(partner_card.get("name", "")).strip_edges()
	if full != "":
		var head: String = full.split("·")[0].strip_edges()
		if head.length() <= 4:
			return head
		var tag_s: String = str(partner_card.get("short_tag", "")).strip_edges()
		return tag_s if tag_s != "" else head.substr(0, 2)
	return fallback_id


## 紧凑 1–2 行角色羁绊短名排布（告别竖长小票）：
## - 已激活羁绊置顶单行：`已激活羁绊：A · B`；
## - 其余未激活羁绊紧跟一行：`其他羁绊：C · D(搭档)`（仅 crew_pair 括号附 1 个简短搭档名）；
## - 未激活羁绊超过 max_inactive（默认 4）条时自动折叠为 `…等 N 项（详见羁绊栏）`。
static func format_compact_synergy_lines(
	card: Dictionary,
	crew: Variant = null,
	max_inactive: int = DEFAULT_MAX_INACTIVE_SYNERGIES
) -> PackedStringArray:
	var out := PackedStringArray()
	if card.is_empty() or crew == null:
		return out
	var syn: SynergySystem = crew.get("synergies") as SynergySystem
	if syn == null or syn.cards.is_empty():
		return out
	var crew_reg: CrewCardRegistry = crew.call("get_registry") as CrewCardRegistry if crew.has_method("get_registry") else null
	var crew_id: String = str(card.get("id", "")).strip_edges()
	var tags: Array = card.get("tags", []) as Array if card.get("tags", []) is Array else []
	var active_ids: Dictionary = {}
	for b_var: Variant in syn.badges:
		if b_var is Dictionary and bool((b_var as Dictionary).get("active", false)):
			active_ids[str((b_var as Dictionary).get("id", ""))] = true

	var active_labels := PackedStringArray()
	var inactive_labels := PackedStringArray()
	var seen_syn_ids: Dictionary = {}
	for syn_card: Dictionary in syn.cards:
		var sid: String = str(syn_card.get("id", ""))
		if sid == "" or seen_syn_ids.has(sid):
			continue
		var mtype: String = str(syn_card.get("match_type", ""))
		var sname: String = str(syn_card.get("name", "")).strip_edges()
		if sname == "":
			continue
		var matched: bool = false
		var display_label: String = sname
		if mtype == "crew_pair":
			var req: Array = syn_card.get("required_crew_ids", []) as Array
			if crew_id != "" and req.has(crew_id):
				matched = true
				for other_var: Variant in req:
					var other_id: String = str(other_var).strip_edges()
					if other_id != "" and other_id != crew_id:
						var other_card: Dictionary = crew_reg.get_card(StringName(other_id)) if (crew_reg != null and crew_reg.has_card(StringName(other_id))) else {}
						display_label = "%s(%s)" % [sname, _short_partner_name(other_card, other_id)]
						break
		elif mtype == "tag":
			var tag_key: String = str(syn_card.get("tag", "")).strip_edges()
			if tag_key != "" and tags.has(tag_key):
				matched = true
		if not matched:
			continue
		seen_syn_ids[sid] = true
		if active_ids.has(sid):
			active_labels.append(display_label)
		else:
			inactive_labels.append(display_label)

	if not active_labels.is_empty():
		out.append("已激活羁绊：" + " · ".join(active_labels))
	if not inactive_labels.is_empty():
		var prefix: String = "其他羁绊：" if not active_labels.is_empty() else "羁绊："
		var lim: int = maxi(max_inactive, 1)
		if inactive_labels.size() > lim:
			var head_arr := PackedStringArray()
			for i: int in range(lim):
				head_arr.append(inactive_labels[i])
			out.append(prefix + " · ".join(head_arr) + " …等 %d 项（详见羁绊栏）" % inactive_labels.size())
		else:
			out.append(prefix + " · ".join(inactive_labels))
	return out


static func build_character_tooltip(
	card: Dictionary,
	form_spec: Dictionary = {},
	block_name_lookup: Callable = Callable(),
	extra_header: String = "",
	crew: Variant = null,
	max_inactive_synergies: int = DEFAULT_MAX_INACTIVE_SYNERGIES
) -> String:
	var card_name: String = str(card.get("name", card.get("id", "")))
	var lines := PackedStringArray()
	var title: String = str(card.get("title", "")).strip_edges()
	var role_summary: String = str(card.get("role_summary", "")).strip_edges()
	var header: String = "【%s】" % card_name
	if title != "":
		header += title
	elif role_summary != "":
		header += role_summary
	lines.append(header)
	if extra_header != "":
		lines.append(extra_header)
	if crew != null and not extra_header.contains("羁绊"):
		lines.append_array(format_compact_synergy_lines(card, crew, max_inactive_synergies))
	if form_spec.is_empty():
		lines.append("专属进化：无")
	else:
		var cond_line: String = evolution_condition_text(form_spec, block_name_lookup, crew)
		if cond_line != "":
			lines.append(cond_line)
		var required_names := PackedStringArray()
		for block_id: String in evolution_active_block_ids(form_spec, crew):
			var shown: String = block_id
			if block_name_lookup.is_valid():
				var resolved: Variant = block_name_lookup.call(block_id)
				if resolved is String and str(resolved).strip_edges() != "":
					shown = str(resolved)
			required_names.append(shown)
		var evo_name: String = str(form_spec.get("evolution_name", "专属进化"))
		var condition_parts := PackedStringArray()
		if not required_names.is_empty():
			condition_parts.append("建成 " + " / ".join(required_names))
		for stat_key: String in (form_spec.get("min_stats", {}) as Dictionary).keys():
			condition_parts.append("%s ≥ %s" % [str(STAT_LABELS.get(str(stat_key), str(stat_key))), str((form_spec.get("min_stats", {}) as Dictionary)[stat_key])])
		if str(form_spec.get("required_flag", "")) != "":
			condition_parts.append("完成关联事件")
		lines.append("专属进化「%s」：%s" % [evo_name, "、".join(condition_parts)])
		var summary: String = str(form_spec.get("evolution_summary", "")).strip_edges()
		if summary != "":
			lines.append("进化后效果：" + summary)
	lines.append("固有词条：")
	lines.append_array(describe_traits(card))
	return "\n".join(lines)


static func synergy_active_bonus_lines(item: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var tier: Dictionary = item.get("current", {}) as Dictionary
	var modifiers: Variant = tier.get("modifiers", [])
	if modifiers is Array:
		for modifier_var: Variant in modifiers as Array:
			if modifier_var is Dictionary:
				lines.append("· " + format_modifier(modifier_var as Dictionary))
	if lines.is_empty():
		var summary: String = str(tier.get("summary", "")).strip_edges()
		if summary != "":
			lines.append("· " + summary)
	return lines
