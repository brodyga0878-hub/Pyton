extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Expedition := preload("res://scripts/expedition.gd")
const Patrol := preload("res://scripts/patrol_encounter.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const STEP := Fixture.STEP
const FILE := "user://patrol-loadout-test.json"
var _checks := 0
var _failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_artillery()
	_test_bulwark()
	_test_legacy()
	_test_dynamic_issuer_guard()
	for path: String in [FILE, FILE + ".previous"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Frontier patrol loadouts: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures: printerr(failure)
	quit(0 if _failures.is_empty() else 1)

func _test_artillery() -> void:
	var pilot := _encounter(Catalog.HEATHER_PORT)
	if not _check(pilot != null, "Accept a normal patrol from the commissioned Heather dock and engage its actual hostile"):
		return
	var initial := pilot.patrol.contacts(pilot)[0]
	_check(initial.variant == Patrol.ARTILLERY and initial.tactic == Patrol.ARTILLERY_HOLD
		and initial.hardened_missiles and initial.beam_range == 410.0,
		"The frontier artillery has an independently visible long-range emitter and guided-warhead protection")
	if not _check(_until(pilot, func() -> bool: return pilot.patrol_status().distance > 305.0, 10.0),
		"Artillery physically opens a range beyond the ordinary player laser instead of merely changing its label"):
		return
	_check(not pilot.patrol.fire_status(pilot).ok and pilot.patrol_status().distance < 410.0,
		"The short player emitter cannot answer from the artillery's effective firing band")
	var health: float = pilot.ship.hull + pilot.combat.shield
	if not _check(_until(pilot, func() -> bool: return _long_beam(pilot), 4.0)
		and pilot.ship.hull + pilot.combat.shield < health,
		"The distant opponent fires a real beam beyond 300 m and damages the player's actual equipment or hull"):
		return
	var shot_at := pilot.orbit_time
	var clock := pilot.patrol.combat_clock()
	_check(float(clock.attack) > 3.0 and float(clock.attack) <= 3.2, "The artillery's slower 3.2-second reload is real")
	var cold := Flight.new()
	if not _check(Session.save_state(pilot.snapshot(), FILE) == OK and cold.restore(Session.load_state(FILE))
		and cold.patrol.snapshot() == pilot.patrol.snapshot() and cold.patrol.combat_clock() == clock,
		"The same long-range trajectory and reload above the old three-second bound survive a real disk restart"):
		return
	for _frame in range(18): _tick(cold)
	_check(_until(cold, func() -> bool: return _long_beam(cold), 3.3)
		and absf(cold.orbit_time - shot_at - 3.2) < 0.06,
		"The restored artillery waits its complete independent cadence before firing again")
	var old := pilot.snapshot()
	old.schema = 72
	_check(not Flight.new().restore(old), "The previous schema cannot invent an artillery loadout")
	var wrong := pilot.patrol.snapshot()
	wrong.origin = Catalog.FRINGE_ARRIVAL_PORT
	_check(not Patrol.new().restore(wrong), "The artillery cannot be reassigned to an unrelated older port")

func _test_bulwark() -> void:
	var pilot := _encounter(Catalog.LIMIT_PORT)
	if not _check(pilot != null, "Accept the separate close-range loadout from the commissioned Limit dock"):
		return
	var contact := pilot.patrol.contacts(pilot)[0]
	_check(contact.variant == Patrol.BULWARK and contact.tactic == Patrol.SHIELDED_PUSH
		and contact.shield == 32.0 and contact.beam_range == 145.0 and not contact.hardened_missiles,
		"The close fighter carries a real separate shield instead of the artillery's long-range protection")
	_aim(pilot, contact.position)
	if not _check(pilot.select_combat_contact(contact.id) and pilot.fire_action()
		and pilot.patrol.enemy_hull == 100.0 and pilot.patrol_status().enemy_shield == 8.0
		and "Щит рейдера" in pilot.status_message,
		"The first ordinary player pulse drains the enemy shield while leaving its hull intact"):
		return
	_until(pilot, func() -> bool: return pilot.combat.fire_denial(pilot.orbit_time).is_empty(), 1.0)
	_aim(pilot, pilot.patrol.contacts(pilot)[0].position)
	if not _check(pilot.fire_action() and pilot.patrol.enemy_hull == 84.0 and pilot.patrol_status().enemy_shield == 0.0,
		"The second pulse consumes the remaining shield and sends only excess damage into the hull"):
		return
	var clock := pilot.patrol.combat_clock()
	var cold := Flight.new()
	if not _check(Session.save_state(pilot.snapshot(), FILE) == OK and cold.restore(Session.load_state(FILE))
		and cold.patrol.snapshot().equipment == pilot.patrol.snapshot().equipment and cold.patrol.combat_clock() == clock,
		"A cold restart preserves depleted enemy equipment and its pending recharge timer"):
		return
	var defensive_health: float = cold.ship.hull + cold.combat.shield
	if not _check(_until(cold, func() -> bool: return _close_beam(cold), 3.0)
		and cold.ship.hull + cold.combat.shield < defensive_health,
		"The shielded role physically pushes into its short attack band and fires real damaging shots"):
		return
	var elapsed := 4.3 - (cold.orbit_time - pilot.orbit_time)
	if elapsed > 0.0: cold.update(elapsed, Vector2.ZERO, 0.0, false, false)
	_check(cold.patrol_status().enemy_shield == 0.0, "Reload cannot instantly replenish a recently hit shield")
	cold.update(0.4, Vector2.ZERO, 0.0, false, false)
	_check(cold.patrol_status().enemy_shield > 0.0 and cold.patrol_status().enemy_shield < 2.0
		and cold.patrol.enemy_hull == 84.0, "After the actual 4.5-second delay only the shield regenerates at its stated rate")
	var encoded := cold.patrol.snapshot()
	var safe := Patrol.new()
	_check(safe.restore(encoded), "Restore the live regenerated loadout through its public API")
	for amount: Variant in [-1.0, 33.0, INF, NAN, "32", true]:
		var forged: Dictionary = JSON.parse_string(JSON.stringify(encoded))
		forged.equipment["shield"] = amount
		var before := safe.snapshot()
		_check(not safe.restore(forged) and safe.snapshot() == before, "Malformed shield reserve is rejected atomically: %s" % str(amount))
	var forged := encoded.duplicate(true)
	forged.erase("equipment")
	_check(not safe.restore(forged) and not safe.restore(encoded, false, true, false),
		"Missing equipment and old-schema claims cannot fabricate a protected hull")
	var previous := cold.snapshot()
	previous.schema = 72
	_check(not Flight.new().restore(previous), "The prior full-game schema rejects the newly introduced protected opponent")
	var delayed := encoded.duplicate(true)
	delayed.equipment["recharge_delay"] = Patrol.ENEMY_SHIELD_DELAY + 0.1
	_check(not safe.restore(delayed), "An impossible recharge countdown cannot be restored")
	_check(not cold.patrol.missile_hit(cold, "not-this-raider", 34.0).size(), "A missile impact for another target cannot change the equipment")
	var shield: float = cold.patrol_status().enemy_shield
	var hull := cold.patrol.enemy_hull
	cold.patrol.missile_hit(cold, str(cold.patrol.contacts(cold)[0].id), 34.0)
	_check(cold.patrol_status().enemy_shield == 0.0 and is_equal_approx(cold.patrol.enemy_hull, hull - (34.0 - shield)),
		"Guided-weapon impact uses the same physical shield absorption instead of bypassing the loadout")

func _test_legacy() -> void:
	for port: int in [0, 10, Catalog.FRINGE_ARRIVAL_PORT]:
		var patrol := Patrol.new()
		_check(patrol.accept(port) and patrol.snapshot().size() == 6 and not patrol.snapshot().has("equipment"),
			"The original mission at port %d retains its old save shape" % port)
	for port: int in [Catalog.HEATHER_PORT, Catalog.LIMIT_PORT]:
		var legacy := Patrol.new()
		var raw := {"phase": Patrol.OUTBOUND, "origin": port, "enemy_hull": 100.0, "encounter_time": 0.0, "completed": 0,
			"tactics": {"variant": Patrol.PURSUER if port == Catalog.HEATHER_PORT else Patrol.SKIRMISHER,
				"mode": "orbit", "offset": [0.0, 0.0, 0.0], "velocity": [0.0, 0.0, 0.0]}}
		_check(legacy.restore(raw, false, true, false) and legacy.snapshot() == raw,
			"An existing frontier encounter keeps its prior loadout after upgrading the game")

func _encounter(port: int) -> Flight:
	var pilot := Flight.new()
	var state := pilot.snapshot()
	for index in range(2):
		state.expedition.projects[index] = {"phase": Expedition.COMPLETE, "sponsor_port": 0, "sponsor": 0,
			"scan_index": Expedition.SURVEY_TOTAL, "build_index": Expedition.BUILD_TOTAL}
		pilot.factions.commission(Expedition.FRONTIER_SYSTEMS[index], 0, 0.0)
	state.factions = pilot.factions.snapshot()
	state.freight.frontier_epochs = [0.0, 0.0]
	var at := pilot.docking_position(port)
	state.system_id = Catalog.system_of_site(port)
	state.docked = port
	state.target = port
	state.position = [at.x, at.y, at.z]
	state.credits = 9000
	if not pilot.restore(state) or not pilot.service_action("combat_shield") or not pilot.patrol_action() or not Fixture.depart(pilot):
		return null
	pilot.position = pilot.patrol.signal_position(pilot) + Vector3.BACK * 108.0
	pilot.velocity = pilot.target_velocity(port)
	for _frame in range(35): _tick(pilot)
	return pilot if pilot.patrol.phase == Patrol.ENGAGED else null

func _test_dynamic_issuer_guard() -> void:
	var pilot := Flight.new()
	var port := Catalog.FIRST_RECURSIVE_PORT_SITE
	if not _check(pilot.scan_galaxy(), "Discover the actual nested-moon settlement through the ordinary radio scan"):
		return
	var state := pilot.snapshot()
	var at := pilot.docking_position(port)
	var drift := pilot.target_velocity(port)
	state.system_id = Catalog.system_of_site(port)
	state.docked = port
	state.target = port
	state.position = [at.x, at.y, at.z]
	state.velocity = [drift.x, drift.y, drift.z]
	state.gear_extension = 1.0
	state.gear_deployed = true
	if not _check(pilot.restore(state) and pilot.station_services_available(),
		"The W08 dynamic berth is an operational real station with a valid cold checkpoint"):
		return
	var before := pilot.snapshot()
	_check(not Patrol.can_issue_from(port) and not pilot.patrol_status().available
		and not pilot.patrol_action() and pilot.snapshot() == before,
		"An operational dynamic station cannot issue a patrol that the existing finite-origin ledger cannot load")
	_check(not Patrol.new().accept(port) and Patrol.can_issue_from(Catalog.HEATHER_PORT)
		and Patrol.can_issue_from(Catalog.LIMIT_PORT), "The shared issuer guard preserves authored frontier patrols")

func _long_beam(pilot: Flight) -> bool:
	return pilot.combat_beams().any(func(beam: Dictionary) -> bool:
		return bool(beam.hostile) and Vector3(beam.from).distance_to(pilot.position) > 300.0)

func _close_beam(pilot: Flight) -> bool:
	return pilot.combat_beams().any(func(beam: Dictionary) -> bool:
		return bool(beam.hostile) and Vector3(beam.from).distance_to(pilot.position) <= 145.0)

func _aim(pilot: Flight, point: Vector3) -> void:
	var direction := pilot.position.direction_to(point)
	pilot.yaw = atan2(-direction.x, -direction.z)
	pilot.pitch = asin(direction.y)

func _tick(pilot: Flight) -> void:
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)

func _until(pilot: Flight, reached: Callable, seconds: float) -> bool:
	for _frame in range(ceili(seconds / STEP)):
		if reached.call(): return true
		_tick(pilot)
	return reached.call()

func _check(ok: bool, label: String) -> bool:
	_checks += 1
	if not ok: _failures.append(label)
	return ok
