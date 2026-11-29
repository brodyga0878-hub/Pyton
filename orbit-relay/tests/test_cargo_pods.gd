extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const CargoPods := preload("res://scripts/cargo_pods.gd")
const Session := preload("res://scripts/session_io.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const SAVE_PATH := "user://cargo-pods-test.json"
const OPEN_SPACE := Vector3(2400.0, 8100.0, 8000.0)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_round_trip_and_recovery()
	_test_tractor_constraints()
	_test_jump_and_expiration()
	_test_legacy_and_corrupt_saves()
	print("Cargo pods integration: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_round_trip_and_recovery() -> void:
	var flight := Flight.new()
	_expect(flight.mining.insert_cargo("circuits", 2) and not flight.jettison_cargo("circuits")
		and flight.mining.cargo_amount("circuits") == 2 and flight.local_cargo_pods().is_empty(),
		"A docked ship cannot eject or lose any cargo")
	if not _expect(Fixture.launch(flight), "Begin a free flight"):
		return
	flight.position = OPEN_SPACE
	flight.velocity = Vector3(16, 7, 4)
	_expect(flight.mining.insert_cargo("ice", 1) and flight.jettison_cargo("circuits") and flight.jettison_cargo("ice"),
		"Eject two occupied slots containing different goods")
	var initial := flight.local_cargo_pods()
	if not _expect(initial.size() == 2 and int(initial[0].id) < int(initial[1].id)
		and initial[0].good == "circuits" and initial[1].good == "ice"
		and flight.mining.cargo_amount("circuits") == 1 and flight.mining.cargo_amount("ice") == 0,
		"The exact goods move from the hold into two independently identified containers"):
		return
	var first: int = initial[0].id
	var second: int = initial[1].id
	var original_target := flight.target
	_expect(flight.target_cargo_pod() and flight.cargo_pod_status().id == first and flight.cargo_pod_status().tracking
		and flight.target_cargo_pod() and flight.cargo_pod_status().id == second
		and flight.target == original_target and not flight.autopilot,
		"Repeated targeting cycles local containers without replacing the ship's navigation course or starting autopilot")
	flight.change_target()
	_expect(not flight.cargo_pod_status().tracking and flight.target != original_target and flight.local_cargo_pods().size() == 2,
		"Cycling to a destination clears the container marker while preserving both containers")
	_expect(not flight.collect_cargo_pod(first) and flight.status_event == "cargo_pod_collect_denied",
		"Recovery requires an installed fragment collector")
	flight.ship.fragment_collector = true
	flight.update(0.5, Vector2.ZERO, 0.0, false, false)
	var displaced := flight.cargo_pod_status(first)
	var origin: Vector3 = initial[0].position
	var drift: Vector3 = initial[0].velocity
	_expect(displaced.position.is_equal_approx(origin + drift * 0.5) and displaced.velocity.is_equal_approx(drift),
		"An ejected container drifts along its own trajectory using the simulation clock")
	_expect(flight.target_cargo_pod(first) and flight.cargo_pod_status(first).tracking,
		"Select a precise container ID for a checkpoint during free flight")
	var checkpoint := flight.snapshot()
	var reopened := Flight.new()
	if not _expect(Session.save_state(checkpoint, SAVE_PATH) == OK and reopened.restore(Session.load_state(SAVE_PATH))
		and reopened.snapshot().cargo_pods == checkpoint.cargo_pods and reopened.cargo_pod_status().tracking,
		"Cold JSON reload preserves the two container trajectories and the selected ID"):
		return
	var pod := reopened.cargo_pod_status(first)
	reopened.position = pod.position + Vector3(0, 0, Flight.FRAGMENT_COLLECT_RANGE + 5.0)
	reopened.velocity = pod.velocity
	_expect(not reopened.cargo_pod_status(first).collectible and not reopened.collect_cargo_pod(first),
		"A valid selected ID cannot be collected outside pickup range")
	reopened.position = pod.position + Vector3(0, 0, 10)
	reopened.velocity = pod.velocity + Vector3(Flight.FRAGMENT_COLLECT_SPEED + 1.0, 0, 0)
	_expect(not reopened.collect_cargo_pod(first) and reopened.local_cargo_pods().size() == 2,
		"Excess relative speed blocks collection without removing the pod")
	reopened.velocity = pod.velocity
	var fill := reopened.mining.free_capacity()
	_expect(reopened.mining.insert_cargo("ore", fill) and not reopened.collect_cargo_pod(first)
		and reopened.local_cargo_pods().size() == 2 and reopened.mining.remove_cargo("ore", fill),
		"A full shared hold refuses the transfer and preserves both container entries")
	_expect(reopened.collect_cargo_pod(first) and reopened.mining.cargo_amount("circuits") == 2
		and not reopened.collect_cargo_pod(first) and not reopened.cargo_pod_status(first).active
		and reopened.local_cargo_pods().size() == 1 and reopened.mining.cargo_amount("ice") == 0,
		"A repeated request for the same ID cannot duplicate its good or accidentally pick the other one")
	_expect(reopened.collect_cargo_pod(second) and reopened.mining.cargo_amount("ice") == 1
		and reopened.local_cargo_pods().is_empty() and not reopened.cargo_pod_status().tracking,
		"The existing collector can recover further containers using the same flight flow")
	var finalized := Flight.new()
	_expect(Session.save_state(reopened.snapshot(), SAVE_PATH) == OK and finalized.restore(Session.load_state(SAVE_PATH))
		and finalized.local_cargo_pods().is_empty() and finalized.mining.cargo_amount("circuits") == 2
		and finalized.mining.cargo_amount("ice") == 1,
		"A second cold reload cannot recreate recovered goods in space")


func _test_tractor_constraints() -> void:
	var flight := _free_flight()
	var previous := flight.snapshot()
	previous.schema = 56
	_expect(flight.restore(previous) and not flight.ship.cargo_tractor,
		"An unmodified 0.112 flight loads without a beam module")
	flight.ship.cargo_tractor = true
	flight.yaw = 0.0
	flight.pitch = 0.0
	flight.roll = 0.0
	if not _expect(flight.mining.insert_cargo("ore", 1) and flight.jettison_cargo("ore"),
		"Prepare a physical ore pod for tractor recovery"):
		return
	var pod := flight.cargo_pod_status()
	var id := int(pod.id)
	var contact: Vector3 = pod.position
	var displacement := Vector3.BACK * 240.0
	var fuel := flight.ship.fuel
	flight.position = contact + Vector3.BACK * (Flight.CARGO_TRACTOR_RANGE + 1.0)
	_expect(not flight.collect_cargo_pod(id) and flight.ship.fuel == fuel,
		"A pod beyond the tractor limit cannot be collected or charge fuel")
	flight.position = contact + displacement
	flight.yaw = PI
	_expect(not flight.collect_cargo_pod(id) and flight.cargo_pod_status(id).active,
		"The beam cannot pick up a pod behind the ship")
	flight.yaw = 0.0
	flight.velocity = pod.velocity + Vector3.RIGHT * (Flight.CARGO_TRACTOR_MAX_SPEED + 1.0)
	_expect(not flight.collect_cargo_pod(id) and flight.ship.fuel == fuel,
		"Relative speed above the tractor limit prevents capture")
	flight.velocity = pod.velocity
	flight.ship.fuel = Flight.CARGO_TRACTOR_FUEL - 0.1
	_expect(not flight.collect_cargo_pod(id) and flight.cargo_pod_status(id).active
		and flight.cargo_tractor_beam().is_empty(), "Insufficient fuel preserves the pod")
	flight.ship.fuel = fuel
	var capacity := flight.mining.free_capacity()
	_expect(flight.mining.insert_cargo("ice", capacity) and not flight.collect_cargo_pod(id)
		and flight.ship.fuel == fuel and flight.mining.remove_cargo("ice", capacity),
		"A packed hold does not charge the module or consume the pod")
	var pending := flight.snapshot()
	var invalid := pending.duplicate(true)
	invalid.schema = 56
	_expect(not flight.restore(invalid) and flight.snapshot() == pending,
		"Reject a tractor masquerading as a fitted module in an older schema")
	invalid = pending.duplicate(true)
	invalid.ship.cargo_tractor = 1
	_expect(not flight.restore(invalid) and flight.snapshot() == pending,
		"Reject a corrupt module flag without mutating the live ship")
	var recovered := Flight.new()
	if not _expect(Session.save_state(pending, SAVE_PATH) == OK and recovered.restore(Session.load_state(SAVE_PATH))
		and recovered.ship.cargo_tractor
		and not recovered.ship.fragment_collector and recovered.cargo_pod_status(id).method == "tractor",
		"The out-of-range pod and independent tractor survive cold load"):
		return
	_expect(recovered.collect_cargo_pod(id) and recovered.mining.cargo_amount("ore") == 1
		and is_equal_approx(recovered.ship.fuel, fuel - Flight.CARGO_TRACTOR_FUEL)
		and recovered.cargo_tractor_beam().end.is_equal_approx(contact)
		and not recovered.collect_cargo_pod(id) and recovered.mining.cargo_amount("ore") == 1,
		"One beam deducts fuel and accepts the right pod exactly once")
	var after := Flight.new()
	_expect(after.restore(recovered.snapshot()) and after.local_cargo_pods().is_empty()
		and after.cargo_tractor_beam().is_empty(), "Cold reload keeps the cargo and drops the transient effect")
	_test_tractor_obstruction(recovered)


func _test_tractor_obstruction(flight: Flight) -> void:
	var center := flight.target_position(2)
	var offset := Vector3.BACK * 112.0
	flight.position = center - offset
	flight.velocity = Vector3.ZERO
	if not _expect(flight.jettison_cargo("ore"), "Eject a physical pod on the far side of an asteroid"):
		return
	var pod := flight.cargo_pod_status()
	flight.position = Vector3(pod.position.x, pod.position.y, center.z + offset.z)
	flight.velocity = pod.velocity
	var fuel := flight.ship.fuel
	_expect(flight.cargo_pod_status().method == "tractor" and not flight.collect_cargo_pod()
		and flight.ship.fuel == fuel and flight.cargo_pod_status().active,
		"An asteroid blocks the beam without charging fuel or creating goods")


func _test_jump_and_expiration() -> void:
	var flight := _free_flight()
	flight.mining.insert_cargo("ore", CargoPods.CAPACITY + 1)
	var issued := 0
	for _index in range(CargoPods.CAPACITY):
		issued += int(flight.jettison_cargo("ore"))
	_expect(issued == CargoPods.CAPACITY and not flight.jettison_cargo("ore")
		and flight.mining.cargo_amount("ore") == 1 and flight.local_cargo_pods().size() == CargoPods.CAPACITY,
		"The active container cap refuses additional ejects without losing another unit")
	var tracked: int = flight.cargo_pod_status().id
	if not _expect(flight.target_cargo_pod(tracked) and flight.plan_jump(Catalog.VELAR_SYSTEM) and flight.start_jump(),
		"Charge a real jump from the system containing loose pods"):
		return
	for _step in range(32):
		if flight.jump_seconds_left <= 0.0:
			break
		flight.update(0.25, Vector2.ZERO, 0.0, false, false)
	_expect(flight.system_id == Catalog.VELAR_SYSTEM and flight.local_cargo_pods().is_empty()
		and not flight.collect_cargo_pod(tracked) and flight.snapshot().cargo_pods.items.size() == CargoPods.CAPACITY
		and flight.snapshot().cargo_pods.tracked == -1,
		"Arrival hides the prior system's pods and clears tracking while retaining their state")
	var resumed := Flight.new()
	if not _expect(resumed.restore(flight.snapshot()), "A save in a different system still validates every prior container"):
		return
	resumed._advance_background_clock(CargoPods.LIFETIME)
	resumed.position = OPEN_SPACE
	_expect(resumed.snapshot().cargo_pods.items.is_empty() and resumed.jettison_cargo("ore")
		and int(resumed.cargo_pod_status().id) > tracked and resumed.local_cargo_pods().size() == 1,
		"Expired pods release capacity without recycling an old action ID")


func _test_legacy_and_corrupt_saves() -> void:
	var flight := _free_flight()
	var legacy := flight.snapshot()
	legacy.schema = 47
	Fixture.remove_expanded_market_from_legacy(legacy)
	legacy.erase("cargo_pods")
	legacy.mining.reserves.resize(Catalog.PRE_RICH_SYSTEMS_DESTINATION_COUNT)
	_expect(flight.restore(legacy) and flight.local_cargo_pods().is_empty() and flight.snapshot().schema == Flight.SAVE_SCHEMA,
		"A schema 47 flight migrates with an empty container ledger")
	flight.mining.insert_cargo("ore", 1)
	if not _expect(flight.jettison_cargo("ore") and flight.target_cargo_pod(), "Create a single tracked ledger for corruption checks"):
		return
	var intact := flight.snapshot()
	var invalid_cases: Array[Dictionary] = []
	var bad := intact.duplicate(true)
	bad.erase("cargo_pods")
	invalid_cases.append(bad)
	bad = intact.duplicate(true)
	bad.cargo_pods.items.append(bad.cargo_pods.items.front().duplicate(true))
	invalid_cases.append(bad)
	bad = intact.duplicate(true)
	bad.cargo_pods.items[0].good = "unknown"
	invalid_cases.append(bad)
	bad = intact.duplicate(true)
	bad.cargo_pods.items[0].created = float(bad.orbit_time) + 1.0
	invalid_cases.append(bad)
	bad = intact.duplicate(true)
	bad.cargo_pods.items[0].velocity = [1000.0, 0.0, 0.0]
	invalid_cases.append(bad)
	bad = intact.duplicate(true)
	bad.cargo_pods.items[0].system = Catalog.VELAR_SYSTEM
	invalid_cases.append(bad)
	bad = intact.duplicate(true)
	bad.cargo_pods.items[0].system = Catalog.SYSTEM_COUNT - 1
	invalid_cases.append(bad)
	for invalid in invalid_cases:
		_expect(not flight.restore(invalid) and flight.snapshot() == intact,
			"Invalid container snapshots are rejected before mutating a live flight")


func _free_flight() -> Flight:
	var flight := Flight.new()
	Fixture.launch(flight)
	flight.position = OPEN_SPACE
	flight.velocity = Vector3.ZERO
	return flight


func _expect(value: bool, description: String) -> bool:
	_checks += 1
	if not value:
		_failures += 1
		printerr(description)
	return value
