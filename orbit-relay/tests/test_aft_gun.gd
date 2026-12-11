extends SceneTree

const Combat := preload("res://scripts/combat_systems.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const FlightText := preload("res://scripts/flight_text.gd")
const Patrol := preload("res://scripts/patrol_encounter.gd")
const Session := preload("res://scripts/session_io.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const AFT := "aft"
const AFT_FOCUS := "combat_turret_aft_focus"
const UPPER_FOCUS := "combat_turret_upper_focus"
const SAVE := "user://fixed-aft-test.json"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	var fitted := _test_mount_and_migration()
	if fitted != null:
		_test_airborne(fitted)
	for failure: String in _failures:
		printerr(failure)
	print("Fixed aft gun integration: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_mount_and_migration() -> Flight:
	var flight := Flight.new()
	flight.credits = 20000
	_expect((Ship.gun_mounts_for(Ship.STARTER_HULL) & Ship.AFT_MOUNT) == 0
		and not flight.service_offer(AFT_FOCUS).compatible and not flight.service_action(AFT_FOCUS),
		"The starter cannot purchase or fit a fixed aft gun")
	flight.update(8.0 * Flight.SHIPYARD_STOCK_SECONDS, Vector2.ZERO, 0.0, false, false)
	if not _expect(flight.shipyard_action("purchase", Ship.HAULER_HULL)
			and (Ship.gun_mounts_for(Ship.HAULER_HULL) & Ship.AFT_MOUNT) != 0
			and flight.service_action(UPPER_FOCUS),
			"Buy the listed heavy hull and fit a different existing upper battery at the real port"):
		return null
	var old := flight.snapshot()
	old["schema"] = 79
	var migrated := Flight.new()
	if not _expect(not old.turret_batteries.fitted.has(AFT)
			and migrated.restore(JSON.parse_string(JSON.stringify(old, "", true, true)))
			and migrated.snapshot().schema == Flight.SAVE_SCHEMA and migrated.snapshot().turret_batteries == old.turret_batteries
			and migrated.combat_equipment_status().turrets.aft.compatible
			and migrated.combat_equipment_status().turrets.aft.weapon.is_empty()
			and migrated.combat_equipment_status().turrets.upper.weapon == Combat.FOCUS
			and migrated.combat_equipment_status().turrets.lower.weapon == Combat.PULSE,
			"Schema 79 keeps both migrated turret configurations and unlocks an empty aft mount"):
		return null
	var forged := old.duplicate(true)
	forged.turret_batteries.fitted[AFT] = old.turret_batteries.fitted.upper.duplicate()
	_expect(not Flight.new().restore(forged), "Schema 79 cannot claim an aft gun it did not support")
	var funds := migrated.credits
	if not _expect(migrated.service_offer(AFT_FOCUS).allowed and migrated.service_action(AFT_FOCUS)
			and not migrated.service_action(AFT_FOCUS) and migrated.credits == funds - Combat.FOCUS_COST,
			"Install a distinct aft laser once with actual port credits"):
		return null
	var starter: String = migrated.shipyard_storage()[0].id
	_expect(migrated.shipyard_storage()[0].stores_turrets.size() == 1
		and migrated.shipyard_action("switch", starter) and migrated.ship.hull_id == Ship.STARTER_HULL
		and not migrated.service_offer(AFT_FOCUS).compatible and not migrated.service_action(AFT_FOCUS)
		and migrated.snapshot().turret_batteries.reserve[Combat.FOCUS] == 1,
		"Switching to an incompatible hull moves the aft laser to reserve")
	var heavy: String = migrated.shipyard_storage()[0].id
	funds = migrated.credits
	if not _expect(migrated.shipyard_action("switch", heavy) and migrated.ship.hull_id == Ship.HAULER_HULL
			and migrated.service_offer(AFT_FOCUS).stored and migrated.service_offer(AFT_FOCUS).cost == 0
			and migrated.service_action(AFT_FOCUS) and migrated.credits == funds,
			"Return to the compatible hull and refit the same reserve laser without another payment"):
		return null
	return migrated


func _test_airborne(flight: Flight) -> void:
	var crew := flight.crew_candidates()
	if not _expect(crew.size() >= 2 and flight.crew_hire(int(crew[0].id)) and flight.crew_hire(int(crew[1].id))
			and flight.patrol_action() and Fixture.depart(flight),
			"The heavy ship hires the required crew and physically departs on a patrol"):
		return
	flight.position = flight.patrol.signal_position(flight) + Vector3.BACK * 108.0
	flight.velocity = Vector3.ZERO
	for _frame in range(35):
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not _expect(flight.patrol.phase == Patrol.ENGAGED, "A live patrol contact is present"):
		return
	var target: Dictionary = flight.patrol.contacts(flight)[0]
	flight.yaw = 0.22
	flight.pitch = -0.07
	flight.roll = 0.18
	var hull := flight.attitude()
	flight.position = Vector3(target.position) - hull.z * 108.0
	var muzzle := flight.position + hull * Ship.aft_muzzle_for(flight.ship.hull_id)
	var pose := Transform3D(Basis.looking_at(hull.z, hull.y), muzzle)
	var status := flight.combat_status(pose, AFT)
	if not _expect(flight.select_combat_contact(target.id) and not flight.fire_status().ok and status.installed
			and status.weapon == Combat.FOCUS and flight.fire_status(pose, AFT).ok
			and flight.fire_status(pose, AFT).id == target.id,
			"A rotated hull locks the real rear contact and aims along its fixed firing axis"):
		return
	var health := flight.patrol.enemy_hull
	var unavailable := FlightText.text("CAMERA_AFT_UNAVAILABLE")
	var steered := Transform3D(pose.basis.rotated(hull.y, 0.02), muzzle)
	var displaced := Transform3D(pose.basis, muzzle + hull.x * 0.6)
	for forged: Variant in [null, steered, displaced]:
		_expect(flight.fire_status(forged, AFT).reason == unavailable and not flight.fire_action(forged, AFT),
			"The fixed mount rejects missing, independently steered or displaced weapon poses")
	_expect(not flight.fire_action(pose) and flight.patrol.enemy_hull == health,
		"Omitting the aft slot cannot turn a forged call into a nose or turret hit")
	var snapshot := flight.snapshot()
	var stale := Flight.new()
	_expect(stale.restore(snapshot) and stale._activate_yard_hull(Ship.STARTER_HULL)
		and not stale.fire_status(pose, AFT).ok and not stale.fire_action(pose, AFT)
		and stale.patrol.enemy_hull == health, "An old aft pose cannot fire after switching to an incompatible hull")
	var aft_heat := float(Combat.PROFILES[Combat.FOCUS].heat)
	if not _expect(flight.fire_action(pose, AFT) and flight.patrol.enemy_hull < health and flight.attitude() == hull
			and flight.combat_beams().any(func(beam: Dictionary) -> bool: return not beam.hostile and beam.from == muzzle)
			and flight.combat_status(pose, AFT).heat == aft_heat and flight.combat.heat == 0.0
			and flight.combat_equipment_status().turrets.upper.heat == 0.0 and not flight.fire_action(pose, AFT),
			"The fixed shot starts from its physical mount and only heats its own battery"):
		return
	var cold := Flight.new()
	if not _expect(Session.save_state(flight.snapshot(), SAVE) == OK and cold.restore(Session.load_state(SAVE))
			and cold.combat_lock_id() == target.id and cold.combat_status(pose, AFT).heat == aft_heat
			and not cold.fire_status(pose, AFT).ok,
			"JSON cold load preserves rear heat, lock and the running aft cooldown"):
		return
	var direction := cold.position.direction_to(target.position)
	cold.yaw = atan2(-direction.x, -direction.z)
	cold.pitch = asin(direction.y)
	_expect(cold.fire_action() and cold.combat.heat == float(Combat.PROFILES[Combat.PULSE].heat)
		and not cold.fire_action() and cold.combat_equipment_status().turrets.aft.heat == aft_heat,
		"A ready nose battery fires during aft cooldown and rejects its own immediate second shot")
	cold._advance_background_clock(float(Combat.PROFILES[Combat.PULSE].cooldown) + 0.01)
	cold.yaw = flight.yaw
	cold.pitch = flight.pitch
	_expect(cold.combat.fire_denial(cold.orbit_time).is_empty() and not cold.fire_status(pose, AFT).ok,
		"The nose battery recharges sooner than the separately fitted aft laser")


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
