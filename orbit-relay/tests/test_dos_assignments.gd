extends "res://tests/test_ffe_story.gd"
## Arrivals are controlled. Use real boarding rules, clocks, launchers, weapons,
## diagnostic ZIPs and UI, without manufacturing any accepted contract.
const Fixture := preload("res://tests/flight_fixture.gd")
const Jobs := preload("res://scripts/dos_assignments.gd")
const Race := preload("res://scripts/wiccan_ware.gd")
const Index := preload("res://scripts/dos_flight_index.gd")


func _run() -> void:
	_addresses()
	_delivery_flight()
	_civilian()
	_reject()
	_combat()
	await _board()
	for failure in failures:
		printerr(failure)
	print("DOS assignments: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _addresses() -> void:
	var seen := {}
	var ports := 0
	_check(Index.all_systems.size() == 128 and Index.STORY_SYSTEMS.size() == 9, "Banks remain disjoint")
	for system: int in Index.STORY_SYSTEMS:
		var ref := Catalog.sector_reference(system)
		var historical := Catalog.DosFlight.Profile.read(ref.id)
		_check(ref.name == historical.name and Catalog.system(system).name == ref.name, "Correct system " + str(ref.name))
		for row: Dictionary in historical.rows:
			if row.kind == "barycenter":
				continue
			var id := Catalog.dos_target(system, row.index)
			_check(id >= 0 and Catalog.system_of_site(id) == system and Catalog.site(id).dos_index == row.index, "Address " + row.name)
			if id == Catalog.star_for(system):
				continue
			_check(Catalog.is_dos_site(id) and not seen.has(id) and Catalog.site(id).dos_name == row.name_en, "Unique " + row.name)
			seen[id] = true
			if Catalog.is_port(id):
				ports += 1
				_check(id in Catalog.ports_for(system), "Operational port " + row.name)
	print("New DOS objects %d including %d ports" % [seen.size(), ports])
	_check(seen.size() == 150 and ports == 51 and seen.has(Catalog.FIRST_STORY_SITE) and seen.has(Catalog.FIRST_TERRITORY_SITE - 1) and not seen.has(Catalog.FIRST_TERRITORY_SITE), "Append-only addresses")
	for key in Jobs.ORDERS:
		for id: int in [Jobs.ORDERS[key].from, Jobs.ORDERS[key].to]:
			_check(id == -1 or Catalog.is_port(id) or key in ["tj", "rock"], "Stage destination " + key)


func _arrive(sim: Flight, site: int) -> void:
	sim.cartography.mark_discovered(Catalog.system_of_site(site), sim.orbit_time)
	_dock(sim, site)


func _order(sim: Flight, key: String, cmd: String, expected: String) -> bool:
	var before := sim.operation_status(key)
	var ok := sim.operation_action(key, cmd)
	var after := sim.operation_status(key)
	_check(not Press.voice_ru(sim, after.voice, after.vars).is_empty() and not Press.voice(sim, after.voice, after.vars).is_empty(), key + " letter")
	return _check(ok and after.stage == expected, "%s %s -> %s (%s) -> %s expected %s" % [key, before.stage, cmd, before.hint, after.stage, expected])


func _accept(sim: Flight, key: String) -> bool:
	return _order(sim, key, "accept", Jobs.ORDERS[key].start)


func _finish(sim: Flight, key: String, cmd: String, payment: int) -> void:
	var before := sim.credits
	_order(sim, key, cmd, "done_paid")
	_check(sim.credits == before + payment and sim._assignments.active.is_empty(), key + " exact award")
	_check(not sim.operation_action(key, cmd) and not sim.operation_action(key, "accept") and sim.credits == before + payment, key + " cannot repeat")
	var pilot := _copy(sim, key)
	_check(not pilot.operation_action(key, cmd) and pilot.operation_status(key).stage == "done_paid", "ZIP prevents second award " + key)


func _delivery_flight() -> void:
	var sim := Flight.new()
	sim.credits = 50000
	var job: Dictionary = Jobs.ORDERS.junior
	_arrive(sim, job.from)
	var goal := Catalog.system_of_site(job.to)
	if not _check(sim.apply_dos_ship(38) and _accept(sim, "junior") and sim.operation_action("junior", "board")
			and sim.operation_action("junior", "follow") and sim.jump_target == goal and Fixture.depart(sim), "Cobra departure from Fort Cousens"):
		return
	sim.change_throttle(0.24)
	for tick in range(1800):
		sim.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if sim.jump_status(goal).ok:
			break
	if not _check(sim.start_jump(), "Depart below hyperspace speed limit"):
		return
	for tick in range(1800):
		sim.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if sim.system_id == goal:
			break
	if not _check(sim.system_id == goal and sim.operation_action("junior", "follow") and sim.target == job.to, "Arrive in Fawaol"):
		return
	sim.set_autopilot(true)
	for tick in range(60 * 600):
		if not sim.autopilot:
			break
		sim.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if _check(sim.docked == job.to, "Touchdown at Edmonds"):
		print("Fort Cousens → Edmonds %.2f s" % sim.orbit_time)
		_finish(sim, "junior", "deliver", 2000)
		var paper: Dictionary = Jobs.Papers.FEEDS.frontier
		var issue := {"published_at": Jobs.Papers._epoch(paper, Jobs.Papers._index(paper, sim.orbit_time) + 1), "articles": []}
		sim._assignments.enrich(sim, "frontier", issue)
		_check(issue.articles.size() == 1 and issue.articles[0].id == "ffe-order-junior" and not issue.articles[0].text.contains("["), "One report in the next issue")
		issue.articles.clear()
		issue.published_at = Jobs.Papers._epoch(paper, Jobs.Papers._index(paper, issue.published_at) + 1)
		sim._assignments.enrich(sim, "frontier", issue)
		_check(issue.articles.is_empty(), "No newspaper reprint")


func _civilian() -> void:
	var sim := Flight.new()
	sim.credits = 20000
	sim._advance_world_calendar(300.0)
	var original := int(sim.passenger_status().free_seats)
	for key: String in ["junior", "duval", "furies", "jen"]:
		if not _accept(sim, key):
			return
		var data: Dictionary = Jobs.ORDERS[key]
		_check(not sim.operation_action("thom", "accept") and not sim.operation_action(key, "board"), "No double booking or remote pickup")
		_arrive(sim, data.from)
		if key != "junior":
			_check(not sim.operation_action(key, "board"), key + " appointment")
			sim._advance_world_calendar(sim._assignments._open_at(key) - sim.orbit_time)
			sim._hold_docked_pose()
		if not _order(sim, key, "board", "carry"):
			return
		_check(sim.passenger_status().free_seats == original - data.seats and sim.mining.ore_hold == 1 - int(data.seats), key + " physical capacity")
		var loaded := _copy(sim, key + " cargo")
		_check(loaded.passenger_status().free_seats == sim.passenger_status().free_seats and loaded.mining.ore_hold == sim.mining.ore_hold, key + " physical capacity restored")
		if key == "jen":
			_arrive(sim, Jobs.ORDERS.duval.from)
			_check(not sim.operation_action(key, "deliver"), "Jan needs the Federation")
		_arrive(sim, sim.operation_status(key).site)
		_finish(sim, key, "deliver", data.amount)
		_check(sim.passenger_status().free_seats == original and sim.mining.ore_hold == 0, "Empty after delivery")
	_check(not sim.operation_action("finn", "accept"), "Two passengers are waiting in Singh")
	_arrive(sim, Jobs.SINGH)
	if not _accept(sim, "finn"):
		return
	_check(sim.passenger_status().free_seats == original - 2, "Two hitchhikers")
	_arrive(sim, Jobs.MOORE)
	_order(sim, "finn", "deliver", "wait")
	_check(sim.passenger_status().free_seats == original and not sim.operation_action("finn", "board"), "Seats free during stay")
	var meeting := sim._assignments._open_at("finn")
	_check(sim.operation_action("finn", "wait_dos") and sim._calendar_wait_until == meeting, "Calendar shortcut")
	sim.reset_time_scale()
	sim._advance_world_calendar(meeting - sim.orbit_time)
	if not _order(sim, "finn", "board", "carry"):
		return
	_arrive(sim, Jobs.SINGH)
	_finish(sim, "finn", "deliver", 6000)
	_accept(sim, "thom")
	_arrive(sim, Jobs.YORKVILLE)
	_finish(sim, "thom", "deliver", 6000)


func _reject() -> void:
	for key: String in ["junior", "furies"]:
		var sim := Flight.new()
		_accept(sim, key)
		_arrive(sim, Jobs.ORDERS[key].from)
		sim._advance_world_calendar(250.0)
		_order(sim, key, "board", "carry")
		var fake := sim.snapshot()
		fake.dos_assignments.back().site = Jobs.SINGH
		_check(not Flight.new().restore(fake), "Wrong pickup rejected")
		fake = sim.snapshot()
		fake.schema = 93
		_check(not Flight.new().restore(fake), "No orders in previous schema")
		sim._launch()
		sim._damage_player(1.0)
		sim._damage_player(1.0)
		_check(sim._assignments.snapshot().size() == 3, "One damage flag only")
		_arrive(sim, Jobs.ORDERS[key].to)
		var cash := sim.credits
		_order(sim, key, "deliver", "done_partial" if key == "junior" else "done_failed")
		_check(sim.credits == cash + (1000 if key == "junior" else 0), "Damaged payload affects payment")
	var wreck := Flight.new()
	_accept(wreck, "duval")
	_arrive(wreck, Jobs.ORDERS.duval.from)
	wreck._advance_world_calendar(250.0)
	_order(wreck, "duval", "board", "carry")
	wreck._launch()
	wreck._damage_player(200.0)
	_check(wreck.mining.ore_hold == 0 and wreck.operation_status("duval").stage == "done_failed", "An artefact does not survive ejection")
	_copy(wreck, "lost cargo")
	var late := Flight.new()
	_accept(late, "thom")
	late._advance_world_calendar(9.0 * Jobs.DAY)
	_check(late._assignments.occupied_seats() == 1 and not late.operation_action("thom", "deliver"), "No expiry teleport")
	_order(late, "thom", "discharge", "done_failed")
	_check(late._assignments.occupied_seats() == 0, "Seat released")
	_accept(late, "til")
	late._advance_world_calendar(1800.0)
	_check(late.operation_status("til").stage == "done_failed", "Missed target")
	_accept(late, "jen")
	_order(late, "jen", "cancel_dos", "done_cancelled")
	var wrong := late.snapshot()
	wrong.dos_assignments.append(wrong.dos_assignments.back())
	_check(not Flight.new().restore(wrong), "Reject repeated cancellation")
	_copy(late, "expired contracts")


func _combat() -> void:
	for key: String in ["til", "thr"]:
		var sim := Flight.new()
		var base := sim.docked
		_accept(sim, key)
		var site: int = Jobs.ORDERS[key].from
		_arrive(sim, site)
		sim._launch()
		_check(sim.operation_contact().is_empty(), "No premature spawn")
		sim._advance_world_calendar(10.0 * Jobs.DAY + 16.0)
		for shot in range(6):
			var enemy := sim.operation_contact()
			if enemy.is_empty():
				break
			var axis: Vector3 = (enemy.position - sim.target_position(Catalog.site(site).ground_body)).normalized()
			sim.position = enemy.position + 95.0 * axis
			sim.velocity = enemy.velocity
			sim._set_orientation(Basis.looking_at(-axis, Vector3.UP).get_rotation_quaternion())
			if not _check(sim.operation_action(key, "follow") and sim.combat_lock_id() == enemy.id and sim.fire_action(), key + " engage " + str(sim.fire_status())):
				break
			if shot == 0:
				var copy := _copy(sim, key + " interception")
				_check(copy.operation_contact().get("hull", -1) == sim.operation_contact().get("hull", 0), "Target damage persisted")
			sim._advance_world_calendar(0.7)
		_check(sim.operation_status(key).stage == "report" and sim.operation_contact().is_empty(), "Target gone " + key)
		_arrive(sim, base)
		_finish(sim, key, "report", Jobs.ORDERS[key].amount)
	var rock := Flight.new()
	var home := rock.docked
	_accept(rock, "rock")
	_approach(rock, Jobs.THOMPSON)
	rock._advance_world_calendar(10.0 * Jobs.DAY)
	_approach(rock, Jobs.THOMPSON)
	rock._set_orientation(Quaternion.IDENTITY)
	_check(not rock.operation_action("rock", "strike"), "No unarmed bombardment")
	var rack := rock.combat.ordnance
	rack.fitted = true
	rack.load_round("dart")
	rack.load_round("lance")
	rock.combat.damaged = "launcher"
	_check(not rock.operation_action("rock", "strike"), "Damaged rack")
	rock.combat.damaged = ""
	_order(rock, "rock", "strike", "report")
	_check(rack.loaded_count() == 0 and not rock.operation_action("rock", "strike"), "Bombardment consumes two missiles once")
	_arrive(rock, home)
	_finish(rock, "rock", "report", 10000)
	var recon := Flight.new()
	_check(not recon.operation_action("tj", "accept"), "Military clearance")
	recon.ship.military_drive = true
	recon.career._award_combat(1)
	if _accept(recon, "tj"):
		_approach(recon, Jobs.SECRET_SITE)
		recon._set_orientation(Quaternion.IDENTITY)
		_check(recon.has_story_equipment(9) and recon.has_story_equipment(60) and recon.has_story_equipment(61), "Temporary hardware")
		_check(not recon.operation_action("tj", "photo"), "Satellite still active")
		_order(recon, "tj", "silence", "satellite")
		_order(recon, "tj", "strike", "photo")
		_check(not recon.has_story_equipment(9) and not recon.has_story_equipment(60), "One launch")
		_order(recon, "tj", "photo", "report")
		_arrive(recon, home)
		_finish(recon, "tj", "report", 12000)
		_check(not recon.has_story_equipment(61), "Cameras returned")


func _board() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var panel := OperationsPanel.new()
	viewport.add_child(panel)
	panel.build()
	var sim := Flight.new()
	panel.open(sim)
	await process_frame
	await process_frame
	_tap(viewport, panel._buttons.tab_dos)
	for key in Jobs.KEYS:
		await process_frame
		await process_frame
		_check(panel._operation_id() == key and panel._layout.size.x <= 854 and panel._layout.size.y <= 480, "Phone layout " + key)
		_tap(viewport, panel._buttons.original)
		_check(panel._original_page == 1 and not panel._detail.text.is_empty(), "Original " + key)
		_tap(viewport, panel._buttons.next_order)
	_tap(viewport, panel._buttons.previous_order)
	_check(panel._operation_id() == "tj", "Wrap around")
	_tap(viewport, panel._buttons.tab_race)
	await process_frame
	_check(panel._buttons.enter.visible and panel._original_page == 0 and not panel._buttons.enter.disabled == (sim.docked == Race.OLD_CURIE), "Race tab")
	panel.close()
	viewport.queue_free()
	await process_frame
