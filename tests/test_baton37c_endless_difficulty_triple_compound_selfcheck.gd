extends Node

const Save := preload("res://core/save_manager.gd")
const Voyage := preload("res://core/voyage.gd")
const Scene := preload("res://scenes/m2_sandbox.tscn")
var failed := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL ", label)


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	get_tree().create_timer(80).timeout.connect(func():
		printerr("WATCHDOG timeout")
		get_tree().quit(1))
	run.call_deferred()


func run() -> void:
	var reg := WeatherCardRegistry.new()
	check(reg.load_from_file(), "registry")
	var triple_seed := -1
	var probabilities := {"easy":0.12,"normal":0.30,"hard":0.50,"lunatic":0.80}
	for level: String in probabilities:
		var counts := [0,0,0,0]
		var voyage := Voyage.new()
		voyage.set_difficulty(level)
		for n in range(3030,3080):
			var w := WeatherSystem.new()
			w.setup(null,null,reg,n)
			w.set_voyage_context("standard",9,3,level)
			for d in range(1,10):
				w.draw_forecast(d)
				check(w.get_forecast_card_ids().size() == (2 if d == 9 and level == "lunatic" else 1), "opening")
				check(is_equal_approx(voyage.pressure(d),1.4 if d == 9 else 1.0), "opening pressure")
			w.set_voyage_context("endless",9,3,level)
			for d in range(10,21):
				w.draw_forecast(d)
				var ids := w.get_forecast_card_ids()
				check(is_equal_approx(w.compound_probability_for_day(d), probabilities[level]),"configured probability")
				counts[ids.size()] += 1
				if ids.size() == 3:
					check(level == "lunatic" and d > 10, "triple eligibility")
					if d == 12:
						triple_seed = n
				for i in ids.size():
					for j in i:
						check(WeatherCardRegistry.are_compound_pair_compatible(reg.get_card(ids[i]), reg.get_card(ids[j])), "conflict")
				w.draw_forecast(d)
				check(ids == w.get_forecast_card_ids(),"repeat forecast")
			w.dispose()
		print("SAMPLES ",level," ",counts)
		check(absf((counts[2]+counts[3])/550.0 - probabilities[level]) < 0.06, "distribution " + level)
		check(counts[3] > 75 if level == "lunatic" else counts[3] == 0, "third frequency")
	check(triple_seed >= 0,"D12 triple")
	if triple_seed >= 0:
		verify_live(triple_seed)
	print("RESULT failed=",failed)
	get_tree().quit(1 if failed else 0)


func verify_live(n: int) -> void:
	var g := Scene.instantiate()
	g.launch_seed = n
	g.launch_difficulty_id = "lunatic"
	g.set_auto_day_events_enabled(false)
	add_child(g)
	g.set_process(false)
	g._cycle.set_process(false)
	g._hazards.set_process(false)
	var w: WeatherSystem = g._weather
	g.voyage.voyage_mode = "endless"
	g._cycle.day_index = 12
	g._sync_voyage()
	for day in range(1,13):
		w.set_voyage_context("standard" if day <= 9 else "endless",9,3,"lunatic")
		w.draw_forecast(day)
	g._route.begin_day(n,12,w,"endless",9)
	var ids := w.get_forecast_card_ids()
	check(ids.size() == 3 and not g._route.is_offer_open(),"triple forecast and route")
	check_badge(g,w.get_forecast_display_names())
	var slot := Save.new("user://test37c.json")
	check(slot.write(g.export_state()) == OK, "write")
	var read := slot.read()
	check(read.error == OK and g.import_state(read.state) and w.get_forecast_card_ids() == ids, "day restore")
	g._cycle.force_next_phase()
	check(w.get_active_card_ids() == ids and w.get_active_secondary_ids().size() == 2,"active triple")
	check_badge(g,w.get_active_display_names())
	var layer = g.weather_vfx_layer
	layer._update_visuals(0.25)
	for id in ids:
		for pid in layer.get_weather_bindings().get(String(id),[]):
			check(layer.get_active_profile_ids().has(pid),"VFX " + pid)
	w.tick(4.25)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(g.export_state()))
	check(g.import_state(snap) and w.get_active_card_ids() == ids, "active restore")
	check(w.export_state().third_rng_state == snap.weather.third_rng_state and is_equal_approx(w.endless.credit,snap.weather.endless_credit), "restore clocks")
	for i in 300:
		w.tick(0.1)
		g._hud.advance_structured_warnings(0.1)
		if g._hud._space_warning_panel.visible:
			check(g._hud._space_warning_panel.get_global_rect().end.x <= 1280,"space warning")
		if g._hud.is_weather_warning_visible():
			check(g._hud._weather_warning_label.get_global_rect().end.x <= 1280,"banner")
		check(g._hazards.get_active_count() <= g._hazards.get_max_active(),"capacity")
	var old: Dictionary = snap.weather.duplicate(true)
	old.erase("active_third_id")
	old.erase("forecast_third_id")
	w.import_state(old)
	check(w.get_active_card_ids().size() == 2,"legacy pair")
	old.active_third_id = old.active_secondary_id
	w.import_state(old)
	check(w.get_active_card_ids().size() == 2,"invalid third")
	var prior := {}
	for level in ["normal","hard","lunatic"]:
		g.apply_difficulty(level)
		var prev := 0.0
		for d in [10,11,12,13,14,15,20,100]:
			w.set_voyage_context("endless",9,3,level)
			w.draw_forecast(d)
			w.activate_night(d)
			var rate := w.endless.effective(g._hazards)
			check(rate > prev and rate > prior.get(d,0.0) and (level == "normal" or rate > 5.2),"growth %s %d" % [level,d])
			prev = rate
			prior[d] = rate
			w.deactivate_night()
			check(w.endless.rate == 0 and w.endless.credit == 0, "clear")
	verify_safety(g, w)
	g.free()


func verify_safety(g: Node, w: WeatherSystem) -> void:
	w.set_voyage_context("endless", 9, 3, "lunatic")
	w.draw_forecast(20)
	check(w.activate_night(20), "safety night active")
	g._hazards.voyage_frozen = true
	var frozen_active: int = g._hazards.get_active_count()
	var frozen_credit: float = w.endless.credit
	w.tick(5.0)
	check(g._hazards.get_active_count() == frozen_active and is_equal_approx(w.endless.credit, frozen_credit), "frozen no spawn or credit")
	g._hazards.voyage_frozen = false
	var full_eff: float = w.endless.effective(g._hazards)
	check(is_equal_approx(w.endless.relief_factor(g._hazards), 1.0), "no relief default")
	g._hazards.set_stat_modifier(&"test_relief", &"spawn_rate_mult", ModifierStack.Op.MULT, -0.3)
	check(w.endless.relief_factor(g._hazards) < 0.75 and w.endless.effective(g._hazards) < full_eff, "artwork relief lowers target")
	g._hazards.set_stat_modifier(&"test_relief", &"spawn_rate_multiplier", ModifierStack.Op.MULT, -0.2)
	check(w.endless.relief_factor(g._hazards) < 0.6, "event relief stacks")
	g._hazards.remove_stat_modifiers_by_source(&"test_relief")
	check(is_equal_approx(w.endless.relief_factor(g._hazards), 1.0), "relief removed")
	w.deactivate_night()
	w.draw_forecast(200)
	check(w.activate_night(200), "extreme endless active")
	var entries: Array[Dictionary] = g._flood.get_stat_modifier_stack().entries_for(FloodSystem.STAT_LEAK_INFLOW_RATE)
	var found := false
	for e: Dictionary in entries:
		if e.get("source_id") == &"endless_seas":
			found = true
			check(float(e.value) <= 1.0 + 0.18 + 0.0001, "leak inflow growth capped")
	check(found and w.endless.rate > 50.0, "extreme rate still grows")
	w.deactivate_night()


func check_badge(g: Node, names: Array[String]) -> void:
	var hud = g._hud
	check(not hud.is_weather_label_clipped() and hud.get_weather_label_rect().end.x <= 1280, "badge bounds")
	check(hud.get_weather_label_text().contains("+".join(names)), "all names")
