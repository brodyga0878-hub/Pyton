extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Commander := preload("res://scripts/commander_record.gd")

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ids := Ship.hull_ids()
	_expect(ids.size() == 45 and Ship.CORE_HULLS.size() == 11, "The fleet keeps all 11 existing hulls and has 45 playable models")
	var titles := {}
	var patterns := {}
	for id: String in ids:
		var profile := Ship.profile(id)
		_expect(not titles.has(profile.name) and profile.id == id, "A stable identifier and unique title: " + id)
		titles[profile.name] = true
		var signature := [profile.dry_mass, profile.roll_rate, profile.thrust_positive, profile.thrust_negative, profile.cargo]
		_expect(not patterns.has(signature), "A distinct flight and cargo profile: " + id)
		patterns[signature] = true
		_test_live_hull(id, profile)
	_expect(Commander.compatible_hulls().size() == 5, "The pre-existing selection for a DOS Commander stays limited to five starter choices")
	_test_versioned_hangar(ids[-1])
	print("Fleet flight integration: %d checks, %d failures" % [checks, failures.size()])
	for failure: String in failures:
		printerr(failure)
	quit(int(not failures.is_empty()))


func _test_live_hull(id: String, profile: Dictionary) -> void:
	var live := Flight.new()
	if id != Ship.STARTER_HULL and not _expect(live._activate_yard_hull(id), "Fit the hull through port systems: " + id):
		return
	var required := int(profile.crew_required)
	var cargo := int(profile.expanded_cargo)
	if not _expect(live.ship.hull_id == id and live.mining.cargo_capacity == int(profile.cargo)
			and live.combat.ordnance.slots.size() == int(profile.missile_rails) and required >= 0 and required <= 2,
			"Hull, crew and ordnance fit the working ship: " + id):
		return
	_expect(profile.dry_mass >= Ship.profile(Ship.SCOUT_HULL).dry_mass
		and profile.thrust_positive.x > 0 and profile.thrust_positive.y > 0 and profile.thrust_positive.z > 0
		and profile.thrust_negative.x > 0 and profile.thrust_negative.y > 0 and profile.thrust_negative.z > 0,
		"Route bounds and six directions of thrust are valid: " + id)
	live.credits = 12000
	if required > 0:
		_expect(not live.dock_action(), "A short-handed crew cannot depart: " + id)
		var candidates := live.crew_candidates()
		for i in required:
			if not _expect(live.crew_hire(int(candidates[i].id)), "Hire a real crew member for " + id):
				return
	if not _expect(live.service_action("cargo") and live.mining.cargo_capacity == cargo
			and live.mining.insert_cargo("ore", cargo) and Fixture.depart(live),
			"A fully loaded ship leaves the real dock: " + id):
		return
	var previous_position := live.position
	var previous_fuel := live.ship.fuel
	live.throttle = 0.6
	for _i in 30:
		live.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	_expect(live.position.distance_to(previous_position) > 0.25 and live.ship.fuel < previous_fuel
		and live.mining.cargo_amount("ore") == cargo and live.docked < 0,
		"Thrust moves the loaded ship and expends fuel: " + id)
	var state := live.snapshot()
	var restored := Flight.new()
	_expect(restored.restore(JSON.parse_string(JSON.stringify(state))) and restored.ship.hull_id == id
		and restored.mining.cargo_amount("ore") == cargo and restored.crew_status().count == required
		and restored.combat.ordnance.slots.size() == int(profile.missile_rails),
		"The active ship, crew, payload and armament survive cold load: " + id)
	if id in ["reverse", "ark", "breakwater"]:
		restored.throttle = 0.0
		var selected := restored.select_target(0)
		restored.set_autopilot(true)
		_expect(selected and restored.autopilot, "Start the loaded return approach: " + id)
		for _frame in 90 * 60:
			if restored.docked == 0 or not restored.autopilot:
				break
			restored.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		_expect(restored.docked == 0 and restored.ship.hull == Ship.MAX_HULL
			and restored.mining.cargo_amount("ore") == cargo,
			"A representative utility, heavy freighter or carrier docks with full cargo: " + id)


func _test_versioned_hangar(new_id: String) -> void:
	var native := Flight.new()
	var previous := native.snapshot()
	previous.schema = Flight.SAVE_SCHEMA - 1
	var loaded := Flight.new()
	_expect(loaded.restore(previous) and loaded.ship.hull_id == Ship.STARTER_HULL,
		"Existing schema 76 still reads the original active ship")
	native._ship_hangar.park(new_id, 82.4, native.docked)
	var state := native.snapshot()
	_expect(loaded.restore(state) and loaded._ship_hangar.rows()[0].hull == new_id,
		"A new hull can be retained in the real persistent hangar")
	state.schema = Flight.SAVE_SCHEMA - 1
	_expect(not loaded.restore(state), "A pre-expansion save cannot claim a hull that did not exist")


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition
