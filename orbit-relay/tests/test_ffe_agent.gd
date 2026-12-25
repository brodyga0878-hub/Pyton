extends "res://tests/test_ffe_expedition.gd"
## D1699, chapters 78–117. Arrivals are controlled, actions are game commands.


func _run() -> void:
	_extract()
	await _letters()
	for failure: String in failures:
		printerr(failure)
	print("Werner evacuation and INRA: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _extract() -> void:
	var sim := Flight.new()
	sim.credits = 4500
	sim._advance_world_calendar(600.0)
	_check(Catalog.system_of_site(Turner.WERNER) == 907287 and Catalog.sector_reference(907287).id == 111507224
		and Catalog.system(907287).name == "Liaethfa" and Catalog.site(Turner.WERNER).name == "Werner Starport"
		and Catalog.site(Catalog.site(Turner.WERNER).ground_body).name == "Gold", "DOS landing address")
	_act(sim, "accept", "letter")
	_dock(sim, Turner.AAAI)
	_act(sim, "deliver", "requiem")
	_dock(sim, Turner.CULLODEN)
	_act(sim, "buy", "briefing")
	_dock(sim, Turner.AAAI)
	var regular := _copy(sim, "own ship")
	_act(regular, "accept", "wreck")
	_approach(regular, Turner.WRECK)
	_check(not regular.operation_action("turner", "abandon"), "No secret assignment without photos")
	var bad := regular.snapshot()
	bad.turner.append({"at":regular.orbit_time, "action":"abandon"})
	_check(not regular.restore(bad), "Reject forged photograph")
	if not _act(sim, "quest", "photograph"):
		return
	_approach(sim, Turner.WRECK)
	_act(sim, "photo", "wreck")
	var forgot := _copy(sim, "unrecovered recorder")
	_dock(forgot, Turner.AAAI)
	forgot.update(0.1, Vector2.ZERO, 0.0, false, false)
	_check(_stage(forgot) == "no_recorder", "AAAI accepts photos even after forgetting the recorder")
	_act(sim, "abandon", "no_recorder")
	_check(not sim.operation_action("turner", "survey") and not sim.operation_action("turner", "report"), "Photo-only choice is final")
	_dock(sim, Turner.AAAI)
	_act(sim, "report", "agent_offer")
	_check(not sim.has_story_equipment(61), "Camera returned")
	var payout := _copy(sim, "agent offer")
	var money := payout.credits
	_act(payout, "decline", "done_paid")
	_check(payout.credits == money + Turner.EXTRACTION_FEE and not payout.operation_action("turner", "decline"), "Only one settlement")
	_copy(payout, "paid")
	_act(sim, "accept", "rendezvous")
	_check(not sim.operation_action("turner", "flowers"), "No remote bulletin")
	var travel := _copy(sim, "assignment")
	_chart_leg(travel, [Turner.WERNER, Turner.AAAI], "Agent in Liaethfa")
	_dock(sim, Turner.WERNER)
	if not _act(sim, "flowers", "roses"):
		return
	var canceled := _copy(sim, "florist")
	_act(canceled, "leave", "aborted")
	_dock(canceled, Turner.AAAI)
	_act(canceled, "report", "done_partial")
	_check(canceled.credits == money + (Turner.EXTRACTION_FEE >> 1), "Partial fee")
	_act(sim, "contact", "agent_call")
	var timeout := _copy(sim, "interview")
	timeout._advance_world_calendar(Turner.ANSWER_WINDOW - 1.0)
	timeout._hold_docked_pose()
	_act(timeout, "proof", "destination")
	timeout = _copy(timeout, "before timer")
	_act(timeout, "decline", "warning")
	_check(not timeout.operation_action("turner", "_arrest"), "Only the clock can trigger a timeout")
	timeout._advance_world_calendar(1.0)
	_check(not timeout.operation_action("turner", "agent"), "Timeout bars late pickup")
	timeout.update(0.1, Vector2.ZERO, 0.0, false, false)
	_check(_stage(timeout) == "done_arrested" and timeout.law_status().detained and not timeout._law.can_depart(), "Changing dialogue does not restart the timer")
	var locked := _copy(timeout, "detained")
	_check(not locked._law.can_depart(), "Detention survives ZIP")
	var surrender := _copy(sim, "surrender choice")
	_act(surrender, "decline", "warning")
	_act(surrender, "arrest", "done_arrested")
	_check(surrender.law_status().detained and surrender._turner.occupied_seats() == 0, "Surrender without boarding")
	_act(sim, "proof", "destination")
	_act(sim, "decline", "warning")
	var before := int(sim.passenger_status().free_seats)
	_act(sim, "agent", "evacuation")
	_check(not sim.operation_action("turner", "agent") and not sim.operation_action("turner", "deliver"), "Board once at Werner")
	var onboard := _copy(sim, "agent aboard")
	_check(onboard._turner.occupied_seats() == 1 and int(onboard.passenger_status().free_seats) == before - 1, "Agent occupies real passenger place")
	_dock(sim, Turner.AAAI)
	_act(sim, "deliver", "debrief")
	_check(int(sim.passenger_status().free_seats) == before and not sim.operation_action("turner", "report"), "Free passenger place and wait")
	bad = sim.snapshot()
	bad.turner.append({"action":"report", "at":sim.orbit_time})
	_check(not sim.restore(bad), "No instant debrief from ZIP")
	sim = _copy(sim, "agent debrief")
	sim._advance_world_calendar(Turner.AGENT_DELAY)
	sim._hold_docked_pose()
	_act(sim, "report", "capsule")
	_check(sim.operation_status("turner").voice == 96, "Original evidence")
	var stop := _copy(sim, "capsule")
	_act(stop, "decline", "done_paid")
	_check(stop.credits == money + Turner.EXTRACTION_FEE, "Refusal after rescue")
	_act(sim, "accept", "polaris")
	_check(sim.ship.military_fuel == sim.ship.military_capacity() and sim.ship.military_waste == 0, "Serviced for Polaris")
	_dock(sim, Turner.SHUTTLE)
	_act(sim, "proof", "inra")
	_contract(sim)


func _contract(sim: Flight) -> void:
	var initial := sim.credits
	_act(sim, "deal", "proposal")
	_act(sim, "proof", "container")
	_act(sim, "deal", "terms")
	var peace := _copy(sim, "contract offer")
	_act(peace, "cooperate", "clones")
	_check(peace.credits == initial and not peace.has_story_equipment(8) and not peace._turner._signed_contract(), "No hidden advance on refusal")
	sim.credits = 1000000000
	_check(not sim.operation_action("turner", "accept") and not sim.has_story_equipment(8), "Overlimit refusal is atomic")
	sim.credits = initial
	if not _act(sim, "accept", "delivery"):
		return
	_check(sim.credits == initial + Turner.INRA_PAYMENT and sim.has_story_equipment(8)
		and not sim.operation_action("turner", "accept") and not sim.operation_action("turner", "strike"), "One advance, no remote activation")
	var missing := sim.snapshot()
	missing.combat.mission_kit.erase(8)
	_check(not sim.restore(missing), "Reject a missing INRA case")
	var civilian := _copy(sim, "sealed delivery")
	_dock(civilian, Turner.HIVE)
	_check(not civilian.operation_action("turner", "strike"), "No activation from the dock")
	_act(civilian, "defect", "confession")
	_check(not civilian.has_story_equipment(8) and civilian.credits == initial + Turner.INRA_PAYMENT, "No secret second payment after defection")
	_act(civilian, "cargo", "done_trade")
	var tour := _copy(sim, "navigation preview")
	_chart_leg(tour, [Turner.HIVE, Turner.WERNER], "Miackce incident and return")
	_launch_at_hive(sim)
	var snapshot := sim._turner.snapshot()
	for i in 3:
		_act(sim, "strike", "armed")
		_act(sim, "withdraw", "delivery")
	_check(sim._turner.snapshot() == snapshot and sim.credits == initial + Turner.INRA_PAYMENT, "Reversible arming")
	_act(sim, "strike", "armed")
	var pos := sim.position
	sim.position = sim.target_position(Turner.HIVE) + Vector3.BACK * 650.0
	_check(not sim.operation_action("turner", "confirm"), "No long range attack")
	sim.position = pos
	sim._set_orientation(Basis.looking_at(Vector3.BACK, Vector3.UP).get_rotation_quaternion())
	_check(not sim.operation_action("turner", "confirm"), "Wrong heading")
	sim._set_orientation(Quaternion.IDENTITY)
	if not _act(sim, "confirm", "strike_flight"):
		printerr(sim.operation_status("turner"))
		return
	_check(not sim.has_story_equipment(8) and not sim.operation_action("turner", "confirm")
		and not sim.combat_beams().is_empty(), "Visible single shot")
	var bad := sim.snapshot()
	bad.turner.append({"action":"_arrived","at":sim.orbit_time})
	_check(not sim.restore(bad), "No forged impact")
	bad = sim.snapshot()
	bad.turner.back().offset = [0, 0, 700]
	_check(not sim.restore(bad), "No forged launch position")
	sim = _copy(sim, "missile over Miackce")
	for i in 240:
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if _stage(sim) == "quarantine":
			break
	if not _check(_stage(sim) == "quarantine", "Reached hive"):
		return
	_check(sim._turner.hive_quarantined() and not sim.station_operational(Turner.HIVE) and sim.diplomacy.status(sim).rows[0].score < 0 and not sim.operation_action("turner", "report"), "Political and docking consequences")
	sim = _copy(sim, "quarantine")
	_check(not sim.station_operational(Turner.HIVE), "Hive stays closed after ZIP")
	var issue := {"published_at":sim.orbit_time, "title":"Universal Scientist", "articles":[]}
	sim._turner.enrich(sim, "science", issue)
	_check(not issue.articles.is_empty() and issue.articles[0].id == "turner-quarantine", "News follows actual impact")
	_dock(sim, Turner.WERNER)
	for side in 2:
		sim._law.record(side, "traffic", sim.orbit_time)
	_check(sim._law.status(1, sim.orbit_time).debt > 0, "Eligible fine")
	_act(sim, "report", "done_strike")
	for side in 2:
		var record: Dictionary = sim._law.status(side, sim.orbit_time)
		_check(record.debt == 0 and record.wanted == 0 and record.counts.traffic > 0, "Sponsor covers active fines, history remains")
	_check(sim.credits == initial + 2 * Turner.INRA_PAYMENT and not sim.operation_action("turner", "report")
		and not sim._turner.hive_quarantined(), "Second payment once")
	_copy(sim, "INRA ending")


func _letters() -> void:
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
	_tap(viewport, panel._buttons.tab_turner)
	for stage: String in Turner.TRANSCRIPTS:
		sim._turner._stage = stage
		sim._turner._log = [{"action": "accept", "at":0.0}]
		panel.refresh()
		await process_frame
		await process_frame
		var text := ""
		for i in 48:
			_tap(viewport, panel._buttons.original)
			if panel._original_page == 0:
				break
			text += panel._detail.text + " "
			await process_frame
			_check(panel._layout.size.x <= 854 and panel._layout.size.y <= 480, "Transcript layout " + stage)
		for id: int in Turner.TRANSCRIPTS[stage]:
			for phrase: String in [Press.voice_ru(sim, id), Press.voice(sim, id)]:
				_check(text.replace("  ", " ").contains(phrase.replace("\n", " ").strip_edges().replace("  ", " ")), "Touchscreen transcript %d" % id)
		_check(panel._original_page == 0, "Transcript returns to actions")
	panel.close()
	viewport.queue_free()
	await process_frame
