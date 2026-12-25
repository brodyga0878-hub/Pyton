extends "res://tests/test_ffe_story.gd"
## Reuse the live ZIP and simulated arrivals, with no manufactured chapter state.


func _run() -> void:
	_expedition()
	for failure: String in failures:
		printerr(failure)
	print("Turner flight, quest hulls and interception: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _chart_roundtrip(sim: Flight) -> void:
	_chart_leg(sim, [Turner.WRECK, Turner.AAAI], "Pleione round trip")
	_chart_leg(sim, [Turner.SHUTTLE, Turner.HIVE], "Polaris and Miackce")
	_chart_leg(sim, [Turner.BUNKER, Turner.HIVE], "Hotice round trip")


func _chart_leg(sim: Flight, route: Array, leg: String) -> void:
	# Test planning and F903 expenditure on a copy. Fuel and storage
	# reset in staffed ports only, never on a moon or in empty space.
	var count := 0
	sim.ship.military_fuel = sim.ship.military_capacity()
	sim.ship.military_waste = 0
	for site: int in route:
		var goal := Catalog.system_of_site(site)
		sim.cartography.mark_discovered(goal, sim.orbit_time)
		var visited := {}
		while sim.system_id != goal:
			if not _check(count < 38 and not visited.has(sim.system_id) and sim._turner._follow(sim, site),
					"Quest plots %s from %s with %s" % [site, sim.system_id, sim.ship.active_jump_fuel()]):
				return
			var fare := sim.jump_tariff(sim.system_id, sim.jump_target)
			visited[sim.system_id] = true
			if not _check(fare > 0 and sim.ship.pay_jump(fare), "Quest jump without remote refuelling"):
				return
			sim.system_id = sim.jump_target
			sim.cancel_route()
			count += 1
	print("%s, %d jumps, %d fuel units, %d waste units" %
		[leg, count, sim.ship.military_capacity() - sim.ship.active_jump_fuel(), sim.ship.military_waste])


func _expedition() -> void:
	var sim := Flight.new()
	sim.credits = 4500
	sim._advance_world_calendar(600.0)
	_check(not sim.apply_dos_ship(46) and not sim.apply_dos_ship(52), "No off-script handover")
	_act(sim, "accept", "letter")
	_dock(sim, Turner.AAAI)
	_act(sim, "deliver", "requiem")
	_dock(sim, Turner.CULLODEN)
	var late := _copy(sim, "calendar")
	late.orbit_time = late._turner.requiem_at(late.orbit_time)
	_check(not late.operation_action("turner", "buy"), "Memorial ticket closes at published time")
	_act(late, "donate", "briefing")
	_check(late.credits == sim.credits - Turner.DONATION, "Late donation charged once")
	_act(sim, "buy", "briefing")
	_dock(sim, Turner.AAAI)
	if not _act(sim, "quest", "photograph"):
		printerr(sim.operation_status("turner"))
		return
	_check(sim.ship.dos_model == 46 and sim.ship.active_name() == "Argent's Quest" and sim.ship.dos_drive == 13
		and sim.has_story_equipment(61) and sim.has_story_equipment(62) and sim.combat.auxiliary_ready(59) and sim.combat.auxiliary_ready(50)
		and sim.ship.cargo_tractor and sim.combat.ordnance.slots.size() == 6, "Quest and onboard equipment")
	var flight := _copy(sim, "Quest")
	if flight.ship.dos_model == 46:
		_chart_roundtrip(flight)
	var forged := sim.snapshot()
	forged.erase("turner")
	_check(not flight.restore(forged), "Restoring unearned story ships is forbidden")
	_approach(sim, Turner.WRECK)
	_check(not sim.operation_action("turner", "survey"), "Quest requires evidence")
	_act(sim, "photo", "wreck")
	_act(sim, "survey", "recorder")
	_dock(sim, Turner.AAAI)
	_act(sim, "report", "assignment")
	_check(not sim.has_story_equipment(61), "AAAI recovered camera")
	_act(_copy(sim, "second mission"), "decline", "done_declined")
	_act(sim, "accept", "polaris")
	_dock(sim, Turner.SHUTTLE)
	_act(sim, "proof", "inra")
	_act(sim, "cooperate", "clones")
	_dock(sim, Turner.HIVE)
	_act(sim, "contact", "offer_aid")
	_act(sim, "accept", "breach")
	_check(sim.has_story_equipment(62) and sim.has_story_equipment(64) and sim.combat.dos_gun == 65
		and sim.combat.ordnance.slots.count("thargoid") == 6, "Hive equipment and weapons")
	_copy(sim, "hive weapons")
	_approach(sim, Turner.BUNKER)
	var center := sim.target_position(Turner.BUNKER)
	var here := sim.position
	sim.position = center - (here - center)
	_check(not sim.operation_action("turner", "breach"), "Cannot open the bunker from the other hemisphere")
	sim.position = here
	if not _act(sim, "breach", "missile"):
		return
	_check(not sim.combat_beams().is_empty() and not sim.operation_action("turner", "_impact"), "Visible missile and no forged impact")
	_copy(sim, "missile in flight")
	forged = sim.snapshot()
	forged.turner.append({"action": "_impact", "at": sim.orbit_time})
	_check(not sim.restore(forged), "No instant impact in ZIP")
	for i in range(240):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if _stage(sim) == "excavate":
			break
	if not _check(_stage(sim) == "excavate", "Rocket impact"):
		return
	sim.gear_deployed = true
	sim.gear_extension = 1.0
	sim._arrive(Vector3.FORWARD)
	_check(not sim._turner.at_storage(sim) and not sim.operation_action("turner", "drill"), "No drilling far from bunker")
	var remote := _copy(sim, "opposite hemisphere")
	_check(remote.mine_action(), "Ore drilling remains available away from the bunker")
	var mining := _copy(remote, "ordinary mining")
	_check(not mining.mining._recover_case, "Ordinary mining cannot turn into a vaccine after a ZIP")
	sim._lift()
	sim.target = Turner.BUNKER
	sim.gear_deployed = true
	sim.gear_extension = 1.0
	sim._arrive()
	_act(sim, "drill", "excavate")
	for i in range(1200):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if sim.mining.phase == sim.mining.READY:
			break
	_act(sim, "recover", "excavate")
	for i in range(180):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if sim.mining.phase == sim.mining.STOWED:
			break
	if not _check(_stage(sim) == "return" and not sim.has_story_equipment(64), "Vaccine acquired"):
		return
	sim._lift()
	sim.update(0.01, Vector2.ZERO, 0.0, false, false)
	_check(_stage(sim) == "ultimatum" and sim.jump_status(Catalog.system_of_site(Turner.HIVE)).reason.contains("INRA"), "Jammer on takeoff")
	var defence := _copy(sim, "INRA ultimatum")
	_act(defence, "fight", "defence")
	if _destroy(defence):
		_check(_stage(defence) == "safe" and not defence._turner.jammed(defence), "Fighting keeps the case")
		_dock(defence, Turner.HIVE)
		_act(defence, "deliver", "reward")
	_act(sim, "surrender", "stolen")
	_check(not sim._turner.jammed(sim), "Surrender releases the drive")
	_dock(sim, Turner.HIVE)
	_check(not sim.operation_action("turner", "deliver"), "No reward without the case")
	_act(_copy(sim, "case lost"), "decline", "done_failed")
	_coerced(_copy(sim, "no contract at Hotice"))
	var evidence := _copy(sim, "INRA missile")
	_check(evidence.has_story_equipment(8), "Equipment issued by INRA")
	_act(evidence, "defect", "confession")
	_check(not evidence.has_story_equipment(8), "Evidence handed over")
	_act(evidence, "cargo", "done_trade")
	_act(sim, "track", "pursuit")
	_check(sim.has_story_equipment(63) and sim.operation_contact().is_empty(), "Tracking device, no target before launch")
	sim._launch()
	if not _destroy(sim):
		return
	_check(_stage(sim) == "debris" and sim.operation_contact().is_empty(), "No further hits after destruction")
	_copy(sim, "case in space")
	var pod := sim.operation_marker()
	if not _check(not pod.is_empty() and pod.id == "turner-case", "Marker tracks the actual wreck"):
		return
	_aim(sim, pod, 14.0)
	var fuel := sim.ship.fuel
	sim.velocity += Vector3.RIGHT * 220.0
	_check(not sim.operation_action("turner", "scoop"), "Cannot scoop at high speed")
	sim.velocity = pod.velocity
	_act(sim, "scoop", "safe")
	_check(not sim.has_story_equipment(63) and sim.ship.fuel < fuel and not sim.operation_action("turner", "scoop"), "Beam consumes propellant once")
	_dock(sim, Turner.HIVE)
	_act(sim, "deliver", "reward")
	if not _act(sim, "build", "construction"):
		printerr(sim.operation_status("turner"))
		return
	_check(not sim.operation_action("turner", "report"), "Construction takes time")
	_copy(sim, "construction")
	sim._advance_world_calendar(Turner.CONSTRUCTION_DELAY)
	sim._hold_docked_pose()
	_act(sim, "report", "homecoming")
	_check(sim.ship.dos_model == 52 and sim.ship.active_name() == "Thargoid War Ship" and sim.combat.dos_gun == 65
		and sim.combat.ordnance.slots.count("thargoid") == 10 and sim.mining.cargo_amount("alien_artefacts") == 1
		and sim.ship.gun_mounts() == 7, "Warship, artefact and weapons")
	var return_trip := _copy(sim, "war ship")
	_chart_leg(return_trip, [Turner.AAAI], "Alliance return")
	_dock(sim, Turner.AAAI)
	_act(sim, "report", "done_alliance")
	_check(not sim.operation_action("turner", "report"), "No duplicate rewards")
	_copy(sim, "alliance ending")


func _aim(sim: Flight, target: Dictionary, distance: float) -> void:
	var axis: Vector3 = (target.position - sim.target_position(target.origin)).normalized()
	sim.position = target.position + axis * distance
	sim.velocity = target.velocity
	sim._set_orientation(Basis.looking_at(-axis, Vector3.UP).get_rotation_quaternion())


func _destroy(sim: Flight) -> bool:
	for i in range(6):
		var enemy := sim.operation_contact()
		if not _check(not enemy.is_empty(), "Physical interceptor"):
			return false
		_aim(sim, enemy, 90.0)
		if not _check(sim.operation_action("turner", "follow") and sim.combat_lock_id() == enemy.id, "Target lock"):
			return false
		if not _check(sim.fire_action(), "Fire into operation " + str(sim.fire_status())):
			return false
		if sim.operation_contact().is_empty():
			return true
		if i == 0:
			var other := _copy(sim, "interceptor damage")
			_check(other.operation_contact().get("hull", -1) == sim.operation_contact().hull, "Interception hull persisted")
			var forged := sim.snapshot()
			forged.turner.back()["damage"] = 10000000
			_check(not sim.restore(forged), "Impossible armour rejected")
		sim._advance_world_calendar(0.6)
	return _check(false, "Vessel destroyed within six shots")


func _coerced(sim: Flight) -> void:
	var before := sim.credits
	_launch_at_hive(sim)
	_act(sim, "strike", "armed")
	_act(sim, "withdraw", "stolen")
	_act(sim, "strike", "armed")
	if not _act(sim, "confirm", "strike_flight"):
		return
	sim = _copy(sim, "coerced launch")
	for n in 240:
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if _stage(sim) == "quarantine":
			break
	_check(_stage(sim) == "quarantine", "Forced strike reaches the hive")
	_dock(sim, Turner.WERNER)
	_act(sim, "report", "done_strike")
	_check(sim.credits == before, "No payment without a prior contract")


func _launch_at_hive(sim: Flight) -> void:
	_dock(sim, Turner.HIVE)
	sim._launch()
	sim.target = Turner.HIVE
	sim.position = sim.target_position(Turner.HIVE) + Vector3.BACK * 180.0
	sim.velocity = sim.target_velocity(Turner.HIVE)
	sim._set_orientation(Quaternion.IDENTITY)
