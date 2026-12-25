extends "res://tests/test_ffe_story.gd"
## A real flight on the mobile clock, plus controlled arrivals at timing boundaries.
const Race := preload("res://scripts/wiccan_ware.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const RACE_REPORT := "user://wiccan-ware.zip"


func _run() -> void:
	_identities()
	_voyage()
	_placements()
	_expiry()
	_receipt()
	_approach_only()
	await _display_race()
	for failure in failures:
		printerr(failure)
	print("Wiccan Ware: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _identities() -> void:
	for row: Array in [[0, "Alex Andrewson", "AA-000"], [0x12345678, "Bob Gonzalez", "FM-419"],
			[9, "Alison Irvin", "PA-512"], [0xffffffff, "May Tracy", "ZZ-999"]]:
		_check(Race.Identity.pilot(row[0]) == row[1] and Race.Identity.registration(row[0]) == row[2],
			"DOS identity vector %d" % int(row[0]))


func _start() -> Flight:
	var sim := Flight.new()
	sim.credits = 50000
	_check(sim.operation_status("race").site == Race.OLD_CURIE and not sim.operation_action("race", "enter"),
		"Registration is only at Old Curie")
	sim.cartography.mark_discovered(Catalog.system_of_site(Race.OLD_CURIE), sim.orbit_time)
	_dock(sim, Race.OLD_CURIE)
	_check(sim.apply_dos_ship(38) and sim.operation_action("race", "enter"), "Enter in a Cobra Mk III")
	var row := sim.operation_status("race")
	_check(row.site == Race.GHANDI and row.stage == "race" and row.voice == 459
			and row.reward >= 1000 and row.reward < 2000 and not row.vars.has(61)
			and not sim.operation_action("race", "enter"), "Start exactly once with no predetermined winner")
	return sim


func _transfer(sim: Flight, label: String) -> void:
	var pilot := Flight.new()
	var result := Session.new().export_report(sim.snapshot(), RACE_REPORT)
	_check(result.ok and Import.load_report(RACE_REPORT, pilot.restore) == OK and pilot.credits == sim.credits
		and pilot.operation_status("race").stage == sim.operation_status("race").stage
		and pilot._race.press_vars() == sim._race.press_vars()
		and pilot._race._field == sim._race._field and pilot._race.snapshot() == sim._race.snapshot(),
		"ZIP restore " + label)


func _voyage() -> void:
	var sim := _start()
	var models := {}
	var pilots := {}
	var registrations := {}
	var last := 0.0
	for rival: Dictionary in sim._race._field:
		_check(rival.finish > last and rival.arrival < rival.finish and rival.departure < rival.arrival
			and rival.fuel > 0 and not pilots.has(rival.pilot) and not registrations.has(rival.registration),
			"Feasible independent flight for %s" % rival.pilot)
		models[rival.model] = true
		pilots[rival.pilot] = true
		registrations[rival.registration] = true
		last = rival.finish
	_check(pilots.size() == 49 and models.size() == 6 and pilots.has("Justine Time")
		and registrations.has("WE O U 1"), "Article 250 reporter aboard the 49-ship field")
	_transfer(sim, "active")
	var goal := Catalog.system_of_site(Race.GHANDI)
	var fuel := sim.ship.active_jump_fuel()
	_check(sim.operation_action("race", "follow") and sim.jump_target == goal, "Set interstellar course")
	_check(Fixture.depart(sim), "Launch from Old Curie")
	sim.change_throttle(0.65)
	for i in range(600):
		sim.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if sim.jump_status(goal).ok:
			break
	var racers := sim._race.contacts(sim)
	_check(not racers.is_empty() and racers.size() <= 6 and racers[0].phase == "departing"
		and not racers[0].hostile and racers[0].velocity.is_finite(), "Local traffic during climb")
	if not _check(sim.start_jump(), "Jump to Alioth"):
		return
	_check(not sim.operation_action("race", "quit_race") and sim._race.contacts(sim).is_empty(),
		"Jump cannot be interrupted by race control")
	for i in range(600):
		sim.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if sim.system_id == goal:
			break
	_check(sim.system_id == goal and sim.ship.active_jump_fuel() < fuel
		and sim.operation_action("race", "follow") and sim.target == Race.GHANDI
		and sim.operation_status("race").voice == 460, "Consumed fuel and selected the actual finish port")
	var before := sim.credits
	sim.set_autopilot(true)
	for i in range(60 * 470):
		if not sim.autopilot:
			break
		sim.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	var row := sim.operation_status("race")
	if not _check(sim.docked == Race.GHANDI and row.stage == "done_first" and row.rank == 1
			and row.voice == 461 and sim.orbit_time < row.first_at, "Real flight and automatic delivery"):
		return
	_check(row.vars[61] == Press._pilot(sim) and row.vars[62].contains("Cobra") and row.vars[64].length() == 6
		and sim.credits == before + row.vars[63] and sim._race.reputation() == 1, "Winner, credits and reputation")
	print("Old Curie → Ghandi %.2f s, first rival %.2f s, prize %d" % [sim.orbit_time, row.first_at, row.reward])
	_transfer(sim, "first")
	var balance := sim.credits
	sim._race.advance(sim)
	_check(not sim.operation_action("race", "collect") and not sim.operation_action("race", "enter")
		and sim.credits == balance, "Prize cannot be paid twice")
	_check(sim.apply_dos_ship(33) and sim._race.press_vars() == row.vars, "Winning hull retained after swap")
	_papers(sim)


func _papers(sim: Flight) -> void:
	for key: String in Race.START_REPORT:
		var feed: Dictionary = Race.Papers.FEEDS[key]
		var epoch := Race.Papers._epoch(feed, Race.Papers._index(feed, sim.orbit_time) + 1)
		var articles := {}
		for at: float in [Race.Papers._epoch(feed, 0), epoch]:
			var issue := {"title": key, "published_at": at, "articles": []}
			sim._race.enrich(sim, key, issue)
			for item: Dictionary in issue.articles:
				_check(not articles.has(item.id) and not item.text.contains("[") and not item.title.is_empty(),
					"Unique dated article " + item.id)
				articles[item.id] = true
		_check(articles.has("wiccan-%d" % int(Race.START_REPORT[key]))
			and articles.has("wiccan-%d" % int(Race.RESULT_REPORT[key])), "Start and finish in " + key)


func _placements() -> void:
	var sim := _start()
	var first := float(sim.operation_status("race").first_at)
	sim._advance_world_calendar(first)
	var leader: Dictionary = sim._race._field.front()
	_check(sim._race.press_vars()[61] == leader.pilot and sim.operation_status("race").rank == 2,
		"Rival arrives even if player never launches")
	var balance := sim.credits
	_dock(sim, Race.GHANDI)
	var row := sim.operation_status("race")
	_check(row.stage == "done_placed" and row.voice == 462 and row.rank == 2 and row.vars[61] == leader.pilot
		and row.vars[62] == leader.ship and row.vars[64] == leader.registration
		and row.reward == floori(row.vars[63] / 100.0) and sim.credits == balance + row.reward
		and sim._race.reputation() == 0, "Finish at exact tie gets consolation")
	_check(Press.voice(sim, 462, row.vars).contains("1 others")
		and Press.voice_ru(sim, 462, row.vars).contains("— 1."), "Actual count ahead in both languages")
	_transfer(sim, "consolation")
	var bad := sim._race.snapshot()
	bad.result.outcome = "first"
	var copy := sim._race.snapshot()
	_check(not sim._race.restore(bad, sim.orbit_time) and sim._race.snapshot() == copy,
		"Forged placement does not replace state")
	var last := _start()
	last._advance_world_calendar(last.operation_status("race").closes_at - 0.25)
	_dock(last, Race.GHANDI)
	_check(last.operation_status("race").rank == 50 and last.operation_status("race").stage == "done_placed",
		"Last arrival inside the consolation window")


func _expiry() -> void:
	var sim := _start()
	var cutoff := float(sim.operation_status("race").closes_at)
	var active := sim._race.snapshot()
	var bad := active.duplicate(true)
	bad.entry.at = 1.0
	_check(not Race.new().restore(bad, 0.0) and not Race.new().restore(active, cutoff),
		"Future start and stale active snapshot rejected")
	bad = active.duplicate(true)
	bad.entry.legacy = 1
	_check(not Race.new().restore(bad, 0.0), "Strict chart type")
	var before := sim.credits
	sim._advance_world_calendar(cutoff)
	_dock(sim, Race.GHANDI)
	_check(sim.operation_status("race").stage == "done_late" and sim.operation_status("race").voice == 463
		and sim.credits == before and not sim.operation_action("race", "collect"), "Cutoff is exclusive")
	_transfer(sim, "late")
	var retired := _start()
	_check(retired.operation_action("race", "quit_race") and not retired.operation_action("race", "enter"),
		"Withdraw permanently")
	retired._advance_world_calendar(cutoff + 1)
	_dock(retired, Race.GHANDI)
	_check(retired.operation_status("race").stage == "done_retired" and retired._race.press_vars().has(61),
		"Rivals continue after withdrawal")
	_transfer(retired, "retired")


func _receipt() -> void:
	var sim := _start()
	sim._advance_world_calendar(45.0)
	sim.credits = Race.MAX_CREDITS
	_dock(sim, Race.GHANDI)
	_check(sim.operation_status("race").stage == "claim" and not sim.operation_action("race", "collect")
		and sim.credits == Race.MAX_CREDITS, "Full wallet holds payout")
	_transfer(sim, "held")
	var bad := sim._race.snapshot()
	bad.result.held = 1
	_check(not Race.new().restore(bad, sim.orbit_time), "Forged receipt")
	sim.credits = 50000
	_check(sim.operation_action("race", "collect") and not sim.operation_action("race", "collect")
		and sim.credits == 50000 + sim.operation_status("race").reward, "Redeem once")
	_transfer(sim, "collected")


func _approach_only() -> void:
	var sim := _start()
	var first := float(sim.operation_status("race").first_at)
	sim._advance_world_calendar(first - 5.0)
	var planet := int(Catalog.site(Race.GHANDI).ground_body)
	_approach(sim, planet)
	sim.position = sim.docking_position(Race.GHANDI) + Vector3.UP * 200.0
	sim._race.advance(sim)
	var traffic := sim._race.contacts(sim)
	_check(not traffic.is_empty() and traffic.front().phase == "landing"
			and traffic.front().pilot == sim._race._field.front().pilot and sim.operation_status("race").stage == "race",
			"Flying near the port with the leader is not a finish")
	sim.landed_site = planet
	sim.landing_direction = Vector3.UP
	sim._race.advance(sim)
	_check(sim.landed and sim.operation_status("race").stage == "race",
		"Landing elsewhere on Wicca's World does not deliver the recording")
	var pod := _start()
	pod._launch()
	pod.ship.hull = 1.0
	_check(pod.eject_escape_pod(), "Eject during an active race")
	pod._advance_world_calendar(1.0)
	_check(pod.operation_status("race").stage == "done_retired", "No delivery from escape pod")


func _display_race() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var panel := OperationsPanel.new()
	viewport.add_child(panel)
	panel.build()
	var sim := Flight.new()
	sim.cartography.mark_discovered(Catalog.system_of_site(Race.OLD_CURIE), sim.orbit_time)
	_dock(sim, Race.OLD_CURIE)
	panel.operation_requested.connect(sim.operation_action)
	panel.open(sim)
	await process_frame
	await process_frame
	_tap(viewport, panel._buttons.tab_race)
	await process_frame
	await process_frame
	_check(panel._buttons.enter.visible and not panel._buttons.enter.disabled
		and panel._detail.text.contains("Old Curie"), "Race available through operations tab")
	_tap(viewport, panel._buttons.enter)
	panel.refresh(sim.status_message)
	await process_frame
	await process_frame
	_check(sim.operation_status("race").stage == "race" and panel._buttons.follow.visible
		and panel._buttons.quit_race.visible and panel._layout.size.x <= 854 and panel._layout.size.y <= 480,
		"Touch starts the race within phone layout")
	_tap(viewport, panel._buttons.original)
	_check(panel._detail.text.contains("Жизнь на краю"), "Race transcript in Russian")
	_tap(viewport, panel._buttons.original)
	_check(panel._detail.text.contains("Life on the Edge"), "Race transcript in English")
	panel.close()
	viewport.queue_free()
	await process_frame
