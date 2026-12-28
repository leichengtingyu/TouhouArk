extends Node

# Single synchronous voyage. No render or physics frame can advance a second clock.
const DT := 0.1
const SCENE := preload("res://scenes/m2_sandbox.tscn")
const FREEZER := "frost_freezer_1x1"
const FUMO := "cirno_fumo_icemaker_2x4"
const FORT := ["fortress_steam_workshop_2x2", "fortress_auto_breaker_1x1",
	"fortress_auto_patcher_1x1", "fortress_heavy_steam_pump_2x1"]
const TEAMS := [
	["sunny_milk","luna_child","star_sapphire","cirno","daiyousei","marisa","lyrica_prismriver"],
	["lunasa_prismriver","merlin_prismriver","lyrica_prismriver","youmu","sakuya","reisen","chen"],
	["remilia","flandre","sakuya","meiling","patchouli","marisa","cirno"]
]
var g
var c: CrewSystem
var e: ScrapEconomy
var h: HazardManager
var f: FloodSystem
var ops: M2DeckOps
var ctl: BuildController
var events: EventSystem
var style: int
var team: Array
var day: int
var deadline: int
var context := ""
var seen: Array = []
var target := Vector2i(-1,-1)
var path: Array[Vector2i] = []
var night: Dictionary
var rules: Dictionary
var out := {"days":[], "flows":{}, "counts":{}, "choices":[], "events":{}, "ranges":{},
	"truncated":false, "won":false, "injected":[], "death":{}, "built":{}, "caps":{}}

func _ready() -> void:
	_simulate.call_deferred()

func _simulate() -> void:
	var args := OS.get_cmdline_user_args()
	var root := OS.get_environment("APPDATA").replace("\\","/").to_lower()
	if args.size() < 3 or not root.contains("/touhouark_v05_") or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(root + "/"):
		get_tree().quit(2)
		return
	deadline = Time.get_ticks_msec() + 120000
	style = int(args[0].substr(1,1))
	var run := int(args[2])
	var replay := args.has("fortress_replay")
	var opening := "normal" if replay else args[1]
	team = TEAMS[(run + ["normal","easy","hard"].find(opening)) % TEAMS.size()]
	out.merge({"style":args[0], "difficulty":args[1], "seed":run})
	seed(run)
	g = SCENE.instantiate()
	g.launch_seed = run
	g.launch_difficulty_id = opening
	g.artwork_gallery_path = "user://diag_art_gallery.json"
	g.guest_chronicle_path = "user://diag_guest_chronicle.json"
	g.formal_save_path = "user://diag_save.json"
	g.set_auto_day_events_enabled(true)
	add_child(g)
	# No rendered frames. Suppress only the deferred discovery popup and water redraw.
	g._artworks.acquired.disconnect(g._on_artwork_acquired)
	EventBus.flood_updated.disconnect(g._view._on_flood_updated)
	c = g._crew
	h = g._hazards
	e = g._economy
	f = g._flood
	ops = g._ops
	ctl = g._controller
	events = g._event_system
	rules = ConfigLoader.load_dict("res://data/synergy_caps.json").caps
	var resume := args.has("resume")
	var start_day := 1
	if resume:
		var profile := OS.get_environment("APPDATA")
		var source := profile.get_base_dir().path_join("checkpoint_" + profile.get_file())
		var checkpoint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
		if checkpoint.is_empty() or not g.import_state(checkpoint.state):
			get_tree().quit(3)
			return
		seen = checkpoint.get("seen", [])
		start_day = maxi(int(checkpoint.get("next_day", 10)), 1)
		out.won = bool(checkpoint.get("won", start_day > 10))
		out["resumed_from_day"] = start_day
	out.initial = [e.get_scrap(), e.get_spirit_jade()]
	EventBus.scrap_changed.connect(_cash.bind(0))
	EventBus.spirit_jade_changed.connect(_cash.bind(1))
	EventBus.breaker_tripped.connect(_trip)
	if style == 3 and not resume:
		c.unlock_all_slots()
		out.injected.append("slots+roster+3_pity_drops")
		for i in 3:
			g._artworks.add_salvage_pity(5)
			g._artworks.resolve_salvage(1)
	if replay:
		out.injected.append("normal_opening")
	var last_day := 10 if args.has("through_nine") else 15
	for token in args:
		if token.begins_with("end_day="):
			last_day = maxi(int(token.substr(8)), start_day)
	for d in range(start_day,last_day + 1):
		day = d
		if d > 1:
			if g.voyage.run_state == "victory":
				if replay:
					g.apply_difficulty(args[1])
					g._cycle.night_duration *= Difficulty.mult(args[1], "night_duration_mult")
				g.continue_endless()
			else:
				g._cycle.force_next_phase()
		var before := e.get_scrap()
		_day()
		if g.voyage.run_state != "running" or _expired():
			break
		_night()
		_snapshot(before)
		if g.voyage.run_state == "victory":
			out.won = true
		if night.complete and g.voyage.run_state != "game_over":
			out.checkpoint = {"state":g.export_state(), "seen":seen, "next_day":day + 1, "won":out.won}
		if out.truncated or g.voyage.run_state == "game_over":
			break
	out.survived = g.voyage.survived_days
	out.outcome = "truncated" if out.truncated else ("survived_15" if out.survived == 15 else g.voyage.run_state)
	if out.outcome == "game_over":
		out.death = {"reason":g.voyage.end_reason,"day":day,"weather":night.get("weather",[]),"trip":night.get("trip",false)}
	out.final = [e.get_scrap(),e.get_spirit_jade()]
	var ids: Array = out.events.keys()
	ids.sort_custom(func(a,b): return out.events[a] > out.events[b])
	out.top10 = ids.slice(0,10)
	print("DIAG_V05\t" + JSON.stringify(out))
	g.queue_free()
	get_tree().quit()

func _expired() -> bool:
	if Time.get_ticks_msec() >= deadline:
		out.truncated = true
	return out.truncated

func _inc(key: String) -> void:
	out.counts[key] = out.counts.get(key,0) + 1

func _cash(_balance: int, delta: int, reason: StringName, index: int) -> void:
	if delta == 0:
		return
	var key := String(reason)
	if key in ["event","dispatch"] and context != "":
		key = context
	if not out.flows.has(key):
		out.flows[key] = [0,0,0,0]
	out.flows[key][index + (2 if delta < 0 else 0)] += delta

func _trip() -> void:
	night.trip = true

func _option_score(opt: Dictionary) -> int:
	if opt.has("dockside_crew_id"):
		var id := StringName(opt.dockside_crew_id)
		var affinity := events._compute_crew_affinity_labels(id,g.build_event_context()).size()
		var stats: Dictionary = c.get_registry().get_card(id).stats
		return 500 + affinity * 100 + int(10 * float(stats.get("repair_rate_mult",1))) + (1000 if style == 2 and id == &"cirno" else 0)
	if str(opt.id).begins_with("dockside_"):
		return -500
	if str(opt.id).begins_with("duo_loot_"):
		return 50 if (str(opt.id) == "duo_loot_emergency") == (g.emergency_items.get_total_count() < 1) else 0
	var score := 0
	for eff in opt.get("effects",[]):
		var p: Dictionary = eff.params
		match str(eff.type):
			"recruit_crew": score += 1000
			"add_scrap": score += int(p.amount)
			"add_spirit_jade": score += int(p.amount) * (12 if e.get_spirit_jade() < 2 else 5)
			"modify_hull": score += mini(int(p.delta), h.get_hull_max()-h.get_hull()) * 10
	return score

func _resolve() -> void:
	while events.is_modal_open() and not _expired():
		var card := events.get_active_card()
		var id := str(card.id)
		var src := str(card.get("source",""))
		var pool := str(card.get("pool",""))
		var key := pool
		if src == "dockside_roster":
			_inc("roster")
			if card.options.size() == 4:
				_inc("three")
		else:
			out.events[id] = out.events.get(id,0) + 1
			if src == "dispatch":
				key = "duo" if card.is_duo_dispatch else "solo"
			elif pool == "day_start":
				_inc(events.get_day_start_last_bucket())
				_inc("literal_" + EventPoolBalancer.classify_day_start_bucket(card))
				if EventPoolBalancer.is_unseen_full_crew_daily(card,c.is_onboard,seen):
					_inc("premiere")
					var members := {}
					for cond in card.conditions:
						if cond.type == EventCardRegistry.COND_CREW_ONBOARD:
							members[cond.params.card_id] = true
						elif cond.type == EventCardRegistry.COND_MIN_CREW_ONBOARD_FROM:
							for member in EventCardRegistry.normalize_group_condition_params(cond.params).card_ids:
								members[member] = true
					_inc("premiere_" + str(members.size()))
			if pool == "day_start":
				seen.append(id)
			_inc(key)
		var opts: Array = card.options.filter(func(o): return o.get("unlocked",true) and o.get("visible",true))
		opts.sort_custom(func(a,b): return _option_score(a) > _option_score(b))
		var done := false
		for opt in opts:
			var base := 0
			for eff in opt.get("effects",[]):
				if eff.type == EventCardRegistry.EFF_ADD_SCRAP:
					base += maxi(0,int(eff.params.amount))
			var cash: int = out.flows.get(key,[0,0,0,0])[0]
			var jade: int = out.flows.get(key,[0,0,0,0])[1]
			var count := c.get_companion_count()
			context = key
			done = events.resolve_option(opt.id,g.build_event_context())
			context = ""
			if done:
				if c.get_companion_count() > count:
					_inc("recruited")
				out.choices.append([day,key,id,str(opt.id),base,out.flows.get(key,[0,0,0,0])[0]-cash,out.flows.get(key,[0,0,0,0])[1]-jade,EventSystem.get_scrap_day_scale(day,pool)])
				break
		if not done:
			_inc("unresolved")
			events.close_modal_without_option()
			break
		if card.get("is_story_milestone",false):
			g._chain_day_start_after_story_milestone()

func _dock() -> void:
	if style != 3 and e.get_spirit_jade() > 0 and e.get_scrap() >= 9 and c.has_free_crew_slot() and not events.is_dockside_recruited_today():
		g.request_dockside_recruitment()
		_resolve()

func _dispatch() -> void:
	for station in [&"investigation",&"salvage",&"offering"]:
		var best := -1
		var who := &""
		for comp in c.get_companions():
			if g._dispatch.can_dispatch(comp.card_id,station):
				var score: int = g._dispatch.get_fit_score(comp.card_id,station)
				if score > best:
					who = comp.card_id
					best = score
		if who != &"":
			context = "dispatch_" + str(station)
			g._on_crew_dispatch_requested(who,station)
			context = ""
			_resolve()

func _expand(limit: int, total: int) -> void:
	# Build from the middle out. Stay within a supported footprint.
	var widths := [8,7] if style != 2 else [10,8,6]
	if style == 2 and _tier() == 3:
		widths = [13,11,8]
	var center := 6
	for i in widths.size():
		var deck: M2DeckOps.DeckInfo = ops.get_decks()[i]
		var cols := ops.get_built_columns(i)
		if i > 0 and cols.is_empty():
			var below: M2DeckOps.DeckInfo = ops.get_decks()[i-1]
			var ladder := Vector2i(center,below.window_row)
			if not g._grid.ladders.has(ladder) and not ctl._try_build_ladder(ladder):
				return
		while cols.size() < widths[i] and c.deck_columns() < total and limit > 0:
			var x := center
			if not cols.is_empty():
				x = cols.min()-1 if cols.min() > 1 and center-cols.min() < cols.max()-center else cols.max()+1
			var cell := Vector2i(x,deck.floor_row)
			var ok := ctl._try_expand_deck(cell) if i == 0 else ctl._try_build_upper_deck(cell)
			if not ok:
				return
			limit -= 1
			cols = ops.get_built_columns(i)
		if limit <= 0 or c.deck_columns() >= total:
			return

func _build(id: StringName, amount := 1) -> bool:
	if c.count_built_blocks(id) >= amount:
		return true
	var def := ctl.definition_for(id)
	if def == null or not g._grid.is_tier_unlocked(def) or g._grid.is_exclusive_locked(def):
		return false
	if e.get_scrap() < e.quote_build_cost(ctl._furniture_cost(id)) or e.get_spirit_jade() < ctl.get_furniture_jade_cost(id):
		return false
	ctl.set_mode(BuildController.BuildMode.FURNITURE)
	if not ctl.select_block(id):
		return false
	for deck in ops.get_decks():
		for x in ops.get_built_columns(deck.index):
			for y in [deck.floor_row,deck.window_row]:
				var cell := FurnitureSpace.placement_origin(ops,Vector2i(x,y),def)
				if ctl._check_furniture(cell,def) == BuildController.OK and ctl.place_at(cell):
					out.built[id] = out.built.get(id,0) + 1
					return true
	return false

func _tier() -> int:
	return g._view.hull_tiers.unlocked_tier_index

func _art() -> void:
	var art: ArtworkSystem = g._artworks
	for i in mini(3,art.get_owned_ids().size()):
		if not _build(&"art_frame_2x1",i+1):
			break
	for occ in g._grid.get_all_occupants():
		if art.is_art_frame(occ.id) and art.get_mounted_artwork(occ.id) == &"":
			var aid := art.get_first_mountable_owned_id()
			if aid != &"":
				art.try_mount(occ.id,aid)

func _day() -> void:
	if style == 3:
		for i in mini(4+day,team.size()):
			if not c.is_onboard(team[i]):
				c.recruit_companion(team[i])
	_resolve()
	while h.get_hull() < h.get_hull_max() and h.repair_hull(e):
		pass
	_dock()
	if g.get_day_ap_remaining() > 1 or (day > 1 and e.get_spirit_jade() == 0 and day % 2 == 0):
		g.perform_day_prayer()
	while g.get_day_ap_remaining() > 0 and g.perform_day_salvage():
		_resolve()
	_expand(2,6)
	_dock()
	_dispatch()
	_build(&"pump_1x1")
	if not f.has_running_source():
		_build(&"donation_box_1x1")
	if c.is_onboard(&"cirno"):
		var ice := FUMO if style == 3 and team == TEAMS[2] else FREEZER
		var other := FREEZER if ice == FUMO else FUMO
		if _build(ice) and c.forms.available(c,&"cirno") and g._grid.is_exclusive_locked(ctl.definition_for(other)):
			_inc(ice + "_verified")
	if style == 2 and _tier() >= 3:
		for id in FORT:
			if not _build(id):
				break
		if g.emergency_items.has_active_workshop():
			for item in ["quick_patch_putty","copper_fuse","wave_ward_talisman"]:
				if g.emergency_items.get_count(item) == 0 and g.emergency_items.can_craft(item).ok:
					g.emergency_items.craft_item(item)
					_inc("crafted")
					break
	if style == 3:
		if team != TEAMS[2] or c.count_built_blocks(FUMO) > 0 or day >= 6:
			_art()
	_expand(4 if style != 1 else 2, 15 if style == 1 else (14 if style == 3 else 32))
	_dock()
	if ops.get_built_columns(1).size() > 1:
		_build(&"pump_1x1",2)
	if style == 1 or _tier() == 3 or (style == 3 and day >= 6):
		_art()
		for id in c.forms.cards:
			if (style == 3 or e.get_spirit_jade() > 1 or c.get_companion_count() >= (3 if style == 1 else 4)) and c.is_onboard(id) and id != &"cirno" and not c.forms.available(c,id):
				if _build(c.forms.cards[id].required_block_id):
					break
	if (day % (3 if style == 1 else 2) == 0 or g._route.get_offer_route_card().get("reward",{}).get("type","") == "add_scrap") and h.get_hull() >= h.get_hull_max()-1 and g.confirm_route_risky():
		_inc("risky")
	g.cancel_active_tool()
	_sample()

func _use(item: String) -> void:
	if g.emergency_items.get_count(item) > 0 and g.emergency_items.use_item(item).ok:
		_inc("used")

func _captain(step: int) -> void:
	var player: Player = g._player
	if step % 5 == 0:
		if f.is_power_tripped():
			_use("copper_fuse")
		if h.get_hull()*2 <= h.get_hull_max():
			_use("quick_patch_putty")
		if g.water_ratio() >= 0.4:
			_use("thaw_brazier")
		if step == 0:
			_use("wave_ward_talisman")
	if not player.is_moving() and not player.is_falling() and not player.is_crew_slip_stunned():
		var pos := player.get_grid_cell()
		var goals: Array[Vector2i] = []
		if f.is_power_tripped():
			goals.append_array(f.get_breaker_cells())
		for issue in h.get_active_hazards():
			if c.is_cell_revealed_to_player(issue.get_cell(),pos):
				goals.append(issue.get_cell())
		if not goals.has(target):
			target = Vector2i(-1,-1)
			path.clear()
		if not goals.is_empty() and (target.x < 0 or path.is_empty() or not path.has(pos)):
			goals.sort_custom(func(a,b): return pos.distance_squared_to(a) < pos.distance_squared_to(b))
			if target.x >= 0:
				goals.push_front(target)
			for cell in goals:
				var stands := HullReachability.get_repair_stand_cells(g._grid,ops,cell,HazardManager.REACH_RADIUS)
				path = CrewNavigator.find_path_to_any(g._grid,ops,pos,stands)
				if not path.is_empty():
					target = cell
					break
		var idx := path.find(pos)
		if idx >= 0 and idx+1 < path.size():
			if not player.try_move(path[idx+1]-pos):
				path.clear()
	player.advance(DT)

func _range(key: String, value: float) -> void:
	if not out.ranges.has(key):
		out.ranges[key] = [value,value]
	var pair: Array = out.ranges[key]
	pair[0] = minf(pair[0],value)
	pair[1] = maxf(pair[1],value)

func _sample() -> void:
	var stack := f.get_stat_modifier_stack()
	for k in rules:
		if k == "inflow":
			for room in f.get_compartments():
				_range("room_pump",f.get_compartment_pump_efficiency_multiplier(room.id))
				_range(k,stack.evaluate(1,FloodSystem.leak_inflow_rate_stat_key(room.id)))
				_range("wave",stack.evaluate(1,ShipPhysics.wave_key(room.id)))
		else:
			_range(k,stack.evaluate(1 if rules[k].op == "MULT" else 0,k))
	_range("spawn_rate_multiplier",h.get_stat_modifier_stack().evaluate(1,&"spawn_rate_multiplier"))
	_range("max_concurrent_hazards",h.get_stat_modifier_stack().evaluate(0,&"max_concurrent_hazards"))

func _night() -> void:
	path.clear()
	target = Vector2i(-1,-1)
	night = {"day":day, "trip":false,"peak_water":0.0,"min_hp":h.get_hull(),"steps":0,
		"crew":c.get_onboard_crew_count(),"tier":_tier(),"weather":g._weather.get_forecast_card_ids(),
		"synergies":[], "caps":[], "timing":[0,0,0,0,0]}
	g._cycle.force_next_phase()
	night["active_weather"] = g._weather.get_active_card_ids()
	var spawn0: int = int(h.get_spawn_diagnostics().get("spawned", 0))
	night.pressure = h.get_current_pressure_profile().rate_multiplier
	night.cap = h.get_max_active()
	night.interval = h.get_spawn_interval() / h.get_compound_spawn_rate_mult()
	if g._weather.endless.rate > 0:
		night.pressure = g._weather.endless.effective(h)
		night.interval = g._weather.endless.base_interval / night.pressure
	for badge in c.synergies.badges:
		if badge.active:
			night.synergies.append(badge.id)
	var caps := c.synergies.get_capped_stats()
	for key in caps:
		night.caps.append(key)
		if not out.caps.has(key):
			out.caps[key] = []
		out.caps[key].append(caps[key])
	_sample()
	var key_e := InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = true
	Input.parse_input_event(key_e)
	Input.flush_buffered_events()
	print("CLOCK ",OS.get_process_id()," ",day," start")
	var times: Array = night.timing
	night.peak_step_ms = 0.0
	night.slow = 0
	while g._cycle.phase == GameCycle.Phase.NIGHT and g.voyage.run_state == "running" and not _expired():
		var start := Time.get_ticks_usec()
		var t := start
		c.advance(DT)
		times[0] += Time.get_ticks_usec()-t
		t = Time.get_ticks_usec()
		f.advance(DT)
		times[1] += Time.get_ticks_usec()-t
		var water: float = g.water_ratio()
		night.peak_water = maxf(night.peak_water,water)
		if g.voyage.tick(water,DT):
			g._finish("game_over","capsized")
			break
		g._weather.tick(DT)
		g.oddity_adapter.tick_night(DT)
		g.sea_monster_adapter.tick_night(DT)
		g._cycle.advance(DT)
		t = Time.get_ticks_usec()
		h.advance(DT)
		times[2] += Time.get_ticks_usec()-t
		if g._cycle.phase == GameCycle.Phase.NIGHT and g.voyage.run_state == "running":
			t = Time.get_ticks_usec()
			_captain(night.steps)
			times[3] += Time.get_ticks_usec()-t
		var ms := (Time.get_ticks_usec()-start)/1000.0
		night.peak_step_ms = maxf(night.peak_step_ms,ms)
		if ms > 16.67:
			night.slow += 1
		night.steps += 1
		night.min_hp = mini(night.min_hp,h.get_hull())
		_sample()
	night["spawned"] = int(h.get_spawn_diagnostics().get("spawned", 0)) - spawn0
	print("CLOCK ",OS.get_process_id()," ",day," end")
	key_e = InputEventKey.new()
	key_e.keycode = KEY_E
	key_e.pressed = false
	Input.parse_input_event(key_e)
	Input.flush_buffered_events()
	for i in 4:
		times[i] /= 1000.0
		times[4] += times[i]

func _snapshot(before: int) -> void:
	var signatures := 0
	var roster := [c.get_captain_id()]
	for companion in c.get_companions():
		roster.append(companion.card_id)
	for id in roster:
		for block in CrewForms.required_blocks(c.forms.cards[id]):
			signatures += c.count_built_blocks(block)
	night.merge({"scrap":e.get_scrap(),"jade":e.get_spirit_jade(),"net":e.get_scrap()-before,
		"hp":h.get_hull(),"max_hp":h.get_hull_max(),"cols":c.deck_columns(),"rooms":f.get_compartment_count(),
		"roster":roster,"signatures":signatures,"items":g.emergency_items.get_total_count(),
		"consumed":out.counts.get("used",0),"art":g._artworks.get_mounted_count(),
		"active":night.synergies.size(),"complete":g.voyage.survived_days >= day})
	out.days.append(night)
